import AppKit
import Testing
@testable import SunpoHUD

private final class RecordingOverlay: ResizeOverlay {
    var shown: [CGRect] = []
    var isVisible = false
    func show(windowRectCG rect: CGRect) { shown.append(rect); isVisible = true }
    func hide() { isVisible = false }
}

/// 画面とマウスを使わずに、リサイズの流れを確かめる
@MainActor
private final class Desk {
    var windows: [WindowInfo]
    let overlay = RecordingOverlay()
    private(set) lazy var tracker = ResizeTracker(
        overlay: overlay,
        listWindows: { [unowned self] in windows },
        findWindow: { [unowned self] id in windows.first { $0.id == id } })

    init(_ bounds: CGRect...) {
        windows = bounds.enumerated().map { WindowInfo(id: CGWindowID($0.offset + 1), bounds: $0.element, ownerPID: 1) }
    }

    func change(_ index: Int, to bounds: CGRect) {
        windows[index] = WindowInfo(id: windows[index].id, bounds: bounds, ownerPID: 1)
        tracker.pollDraggingWindow()
    }
}

private let base = CGRect(x: 100, y: 100, width: 400, height: 300)

@MainActor
@Test func showsOnlyWhileTheSizeIsChanging() {
    let desk = Desk(base)
    desk.tracker.handleMouseDown(at: CGPoint(x: 500, y: 250))
    desk.tracker.pollDraggingWindow()
    #expect(desk.overlay.shown.isEmpty)

    let wider = CGRect(x: 100, y: 100, width: 450, height: 300)
    desk.change(0, to: wider)
    #expect(desk.overlay.shown == [wider])
    // 元のサイズに戻っても、離すまでは表示を続ける
    desk.change(0, to: base)
    #expect(desk.overlay.shown == [wider, base] && desk.overlay.isVisible)

    desk.tracker.handleMouseUp()
    #expect(!desk.overlay.isVisible)
    desk.change(0, to: wider)
    #expect(desk.overlay.shown.count == 2)
}

@MainActor
@Test func movingAWindowShowsNothing() {
    let desk = Desk(base)
    desk.tracker.handleMouseDown(at: CGPoint(x: 300, y: 102))
    desk.change(0, to: base.offsetBy(dx: 50, dy: 50))
    desk.tracker.handleMouseUp()
    #expect(desk.overlay.shown.isEmpty)
}

@MainActor
@Test func draggingInsideTheFrontWindowIgnoresTheOneBehind() {
    // 手前のウインドウの内側で、後ろのウインドウの右端に重なる点
    let desk = Desk(CGRect(x: 300, y: 50, width: 600, height: 600), base)
    desk.tracker.handleMouseDown(at: CGPoint(x: 500, y: 250))
    desk.change(1, to: CGRect(x: 100, y: 100, width: 450, height: 300))
    #expect(desk.overlay.shown.isEmpty)
    desk.tracker.handleMouseUp()
}

@MainActor
@Test func stoppingWhileResizingHidesTheOverlay() {
    let desk = Desk(base)
    desk.tracker.handleMouseDown(at: CGPoint(x: 500, y: 250))
    desk.change(0, to: CGRect(x: 100, y: 100, width: 450, height: 300))
    #expect(desk.overlay.isVisible)
    desk.tracker.stop()
    #expect(!desk.overlay.isVisible)
    desk.change(0, to: base)
    #expect(desk.overlay.shown.count == 1)
}

@MainActor
@Test func startsAndStopsAnyNumberOfTimes() {
    let tracker = Desk(base).tracker
    #expect(!tracker.isRunning)
    tracker.stop()
    for _ in 0..<2 {
        tracker.start()
        tracker.start()
        #expect(tracker.isRunning)
        tracker.stop()
        #expect(!tracker.isRunning)
    }
}

@Test(arguments: [
    (CGPoint(x: 505, y: 250), true),   // 右端の少し外側
    (CGPoint(x: 507, y: 250), false),
    (CGPoint(x: 495, y: 250), true),   // 右端の少し内側
    (CGPoint(x: 480, y: 250), false),
    (CGPoint(x: 480, y: 380), true),   // 角の丸みの内側
    (CGPoint(x: 300, y: 250), false),
])
func findsTheEdge(point: CGPoint, expected: Bool) {
    #expect(isNearEdge(cgPoint: point, of: base) == expected)
}

@Test(arguments: [
    (1024, 768, "XGA (4:3)"), (1366, 768, "FWXGA (16:9)"), (1280, 800, "WXGA (16:10)"),
    (500, 500, "- (1:1)"), (800, 1280, "- (10:16)"), (1300, 1000, "- (13:10)"),
    (1301, 1000, "- (1.30:1)"), (1000, 1301, "- (1:1.30)"), (0, 100, "- (-)"),
])
func describesTheSize(width: Int, height: Int, expected: String) {
    #expect(sizeDescription(width: width, height: height) == expected)
}
