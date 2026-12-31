// リサイズ中のウインドウを囲む枠と、サイズの表示

import AppKit

// MARK: - オーバーレイ

final class OverlayView: NSView {
    /// 囲みたいウインドウの矩形 (AppKitのスクリーン座標)
    var targetRectScreen: NSRect?
    /// オーバーレイウインドウの原点 (スクリーン座標)。描画時にローカル座標へ変換する
    var windowOrigin: NSPoint = .zero
    var sizeText: String = ""

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let target = targetRectScreen else { return }
        let rect = NSRect(
            x: target.minX - windowOrigin.x,
            y: target.minY - windowOrigin.y,
            width: target.width,
            height: target.height
        )

        // ウインドウ全体を囲む矩形
        let outline = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        outline.lineWidth = 2
        NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
        outline.fill()
        NSColor.controlAccentColor.setStroke()
        outline.stroke()

        guard !sizeText.isEmpty else { return }

        // ウインドウの中央にサイズと名称・アスペクト比を表示 (2行、中央揃え)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
        ]
        let measured = sizeText.size(withAttributes: attributes)
        let textSize = NSSize(width: ceil(measured.width), height: ceil(measured.height))
        let padding: CGFloat = 8
        let labelSize = NSSize(width: textSize.width + padding * 2, height: textSize.height + padding * 2)

        var origin = NSPoint(x: rect.midX - labelSize.width / 2, y: rect.midY - labelSize.height / 2)

        // ウインドウが画面からはみ出していてもラベルが見えるように、
        // 「ウインドウの中央がある画面」(なければ最も広く重なっている画面) の内側に収める
        var clampRect = bounds
        let center = NSPoint(x: target.midX, y: target.midY)
        func overlapArea(_ screen: NSScreen) -> CGFloat {
            let overlap = screen.frame.intersection(target)
            return overlap.width * overlap.height
        }
        let screens = NSScreen.screens
        if let screen = screens.first(where: { $0.frame.contains(center) })
            ?? screens.max(by: { overlapArea($0) < overlapArea($1) }) {
            let inter = bounds.intersection(screen.frame.offsetBy(dx: -windowOrigin.x, dy: -windowOrigin.y))
            if !inter.isNull { clampRect = inter }
        }
        origin.x = min(max(origin.x, clampRect.minX + 2), clampRect.maxX - labelSize.width - 2)
        origin.y = min(max(origin.y, clampRect.minY + 2), clampRect.maxY - labelSize.height - 2)
        let labelRect = NSRect(origin: origin, size: labelSize)

        let bg = NSBezierPath(roundedRect: labelRect, xRadius: 6, yRadius: 6)
        NSColor.black.withAlphaComponent(0.78).setFill()
        bg.fill()

        sizeText.draw(in: labelRect.insetBy(dx: padding, dy: padding), withAttributes: attributes)
    }
}

/// サイズの表示先。テストでは画面に出さないものに差し替える
protocol ResizeOverlay: AnyObject {
    func show(windowRectCG rect: CGRect)
    func hide()
}

final class OverlayController: ResizeOverlay {
    private var window: NSWindow?
    private let view = OverlayView()
    /// ラベルを表示するための余白 (対象ウインドウの周囲にこの分だけ広げる)
    /// ウインドウがラベルより小さいときや、画面の端に寄せたラベルがウインドウの外に
    /// 出るときのために、ラベルの幅 (最大で約170pt) が収まる広さにする
    private let margin: CGFloat = 200

    private func obtainWindow() -> NSWindow {
        if let window { return window }
        let w = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true // マウス操作を一切邪魔しない
        w.level = .statusBar
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        w.animationBehavior = .none // 表示/非表示をアニメーションさせない
        w.contentView = view
        window = w
        return w
    }

    func show(windowRectCG rect: CGRect) {
        let target = toNSRect(rect)
        let frame = target.insetBy(dx: -margin, dy: -margin)
        let w = obtainWindow()
        // 先に中身を更新してから、ウインドウの移動と再描画を同時に行う
        // (移動だけ先にすると、枠が1フレームずれて見えることがある)
        view.frame = NSRect(origin: .zero, size: frame.size)
        view.windowOrigin = frame.origin
        view.targetRectScreen = target
        let width = Int(rect.width.rounded())
        let height = Int(rect.height.rounded())
        view.sizeText = "\(width) × \(height)\n\(sizeDescription(width: width, height: height))"
        if w.frame != frame {
            w.setFrame(frame, display: true)
        } else {
            view.needsDisplay = true
        }
        if !w.isVisible { w.orderFrontRegardless() }
    }

    func hide() {
        view.targetRectScreen = nil
        view.sizeText = ""
        window?.orderOut(nil)
    }

    var isShowing: Bool { view.targetRectScreen != nil }
}
