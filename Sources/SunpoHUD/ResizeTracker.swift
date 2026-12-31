// マウスの監視と、リサイズ中のウインドウの追跡
//
// 仕組み:
//  - CGWindowList で画面上のウインドウ一覧 (位置と大きさ) を取得する
//  - ウインドウの縁 (約6pt以内、外側含む。角は丸みがあるので内側24pt以内) でドラッグが始まったら、そのウインドウを
//    リサイズ候補として記録する。候補の探索は、カーソルを含む一番手前のウインドウで
//    打ち切る (背面ウインドウの誤検出防止)
//  - 押下時点のサイズを覚えておき、実際にサイズが変わった時点で初めてオーバーレイを
//    表示する (タイトルバーのクリックやウインドウ移動では表示しない)
//  - ドラッグ中は対象ウインドウだけを CGWindowList (.optionIncludingWindow) で
//    約60fps取得し、矩形と数値を追従させる
//  - オーバーレイは「対象ウインドウ＋ラベル用の余白」の大きさの小さなウインドウで、
//    対象に追従して動く (全画面1枚ではないので、マルチディスプレイでも対象のある
//    画面に描画される)
//  - マウスボタンを離したらオーバーレイを消す
//
// 注意: 他アプリのウインドウの「リサイズ開始/終了」を知らせる公式APIはないため、
// マウスの押下/解放とウインドウ矩形の変化から推定している。
// マウスイベントのグローバル監視とウインドウ矩形の取得には「アクセシビリティ」
// 許可は不要 (2026-11-22、許可オフの状態で動作することを実機確認済み)。
// 許可が必要になるのはキーイベントの監視などに限られる。

import AppKit

// MARK: - リサイズ追跡

/// 他のアプリのウインドウをマウスでリサイズしている間、枠とサイズを表示する。
/// メインスレッドで使う。使っている間は、このインスタンスを持ち続ける
public final class ResizeTracker {
    private let overlay: ResizeOverlay
    private let listWindows: () -> [WindowInfo]
    private let findWindow: (CGWindowID) -> WindowInfo?
    private var monitors: [Any] = []
    private var draggingID: CGWindowID?
    /// 押下時点のウインドウサイズ。実際にサイズが変わるまで表示しない
    private var dragStartSize: CGSize?
    /// 一度サイズ変化を検出したら、そのドラッグ中は表示を続ける
    private var hudVisible = false
    private var pollTimer: Timer?

    public convenience init() {
        self.init(overlay: OverlayController(), listWindows: windowsFrontToBack, findWindow: window(withID:))
    }

    init(overlay: ResizeOverlay, listWindows: @escaping () -> [WindowInfo], findWindow: @escaping (CGWindowID) -> WindowInfo?) {
        self.overlay = overlay
        self.listWindows = listWindows
        self.findWindow = findWindow
    }

    deinit { stop() }

    /// マウスを監視しているか
    public var isRunning: Bool { !monitors.isEmpty }

    /// マウスの監視を始める。監視中に呼んでも何もしない
    public func start() {
        guard !isRunning else { return }
        // ホバーでは表示しない (縁をなぞるたびに出て目がちらつくため)。
        // 表示はドラッグで実際にサイズが変わってから、マウスを離すまで。
        addMonitor(.leftMouseDown) { [weak self] _ in self?.handleMouseDown(at: toCGPoint(NSEvent.mouseLocation)) }
        addMonitor(.leftMouseUp) { [weak self] _ in self?.handleMouseUp() }
    }

    /// マウスの監視を止める。リサイズの途中なら、表示も消す
    public func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        handleMouseUp()
    }

    private func addMonitor(_ mask: NSEvent.EventTypeMask, handler: @escaping (NSEvent) -> Void) {
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) {
            monitors.append(monitor)
        }
    }

    func handleMouseDown(at cg: CGPoint) {
        guard let target = resizeTarget(atCGPoint: cg) else { return }
        draggingID = target.id
        dragStartSize = target.bounds.size
        hudVisible = false
        startPolling()
        // ここではまだ表示しない
    }

    /// ドラッグ開始位置からリサイズ対象のウインドウを探す。
    /// 縁つかみはウインドウの数px外側 (影のあたり) で起こることが多いため、
    /// 「点を含むウインドウ」だけでなく「縁の帯 (外側含む) に点があるウインドウ」も候補にする。
    /// ただし、点を含む一番手前のウインドウより後ろのウインドウは候補から外す
    /// (前面ウインドウの内側をクリックしたのに背面ウインドウを誤検出しないため)。
    private func resizeTarget(atCGPoint cg: CGPoint) -> WindowInfo? {
        let wins = listWindows()
        let limit = wins.firstIndex { $0.bounds.contains(cg) }.map { $0 + 1 } ?? wins.count
        let candidates = wins.prefix(limit)
        // 1) 点が内側にあり、かつ縁に近いウインドウを優先
        //    (角を広げた判定はここでは使わない。手前のウインドウの縁のすぐ外側をつかんだときに、
        //    背面ウインドウの角を優先してしまわないようにするため)
        if let w = candidates.first(where: {
            $0.bounds.contains(cg) && isNearEdge(cgPoint: cg, of: $0.bounds, cornerTolerance: 0)
        }) {
            return w
        }
        // 2) 点がウインドウの外側でも縁の帯の中にあるウインドウ、または角の丸みの内側に点があるウインドウ
        return candidates.first { isNearEdge(cgPoint: cg, of: $0.bounds) }
    }

    func handleMouseUp() {
        draggingID = nil
        dragStartSize = nil
        hudVisible = false
        stopPolling()
        overlay.hide()
    }

    private func startPolling() {
        stopPolling()
        // グローバルモニタのハンドラはメインスレッドで呼ばれるので、そのままタイマーを作る。
        // ドラッグ中は約60fpsで対象ウインドウの矩形を追いかける
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.pollDraggingWindow()
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func pollDraggingWindow() {
        guard let id = draggingID, let startSize = dragStartSize, let win = findWindow(id) else { return }
        if !hudVisible {
            // サイズが実際に変わるまでは表示しない
            // (タイトルバーのクリック、ウインドウ移動、スクロールバー操作などを除外)
            guard win.bounds.size != startSize else { return }
            hudVisible = true
        }
        overlay.show(windowRectCG: win.bounds)
    }
}
