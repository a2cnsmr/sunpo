// 画面上のウインドウの位置と大きさの取得、座標の変換、縁の判定

import AppKit
import CoreGraphics

// MARK: - 座標変換
//
// AppKit (NSEvent / NSScreen) は左下原点、CGWindowList は左上原点 (プライマリ画面基準)。
// プライマリ画面の高さを使って相互変換する。

var primaryScreenHeight: CGFloat {
    NSScreen.screens.first?.frame.height ?? 0
}

func toCGPoint(_ point: NSPoint) -> CGPoint {
    CGPoint(x: point.x, y: primaryScreenHeight - point.y)
}

func toNSRect(_ rect: CGRect) -> NSRect {
    NSRect(
        x: rect.origin.x,
        y: primaryScreenHeight - rect.origin.y - rect.height,
        width: rect.width,
        height: rect.height
    )
}

// MARK: - ウインドウ情報

struct WindowInfo {
    let id: CGWindowID
    let bounds: CGRect // CG座標 (左上原点)
    let ownerPID: pid_t
}

func windowsFrontToBack() -> [WindowInfo] {
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
        return []
    }
    let myPID = ProcessInfo.processInfo.processIdentifier
    var result: [WindowInfo] = []
    for info in raw {
        guard
            let number = info[kCGWindowNumber as String] as? NSNumber,
            let layer = info[kCGWindowLayer as String] as? NSNumber,
            let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
            let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
            let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
        else { continue }

        if layer.intValue != 0 { continue }              // 通常のウインドウだけ
        if pid.int32Value == myPID { continue }           // 自分 (オーバーレイ等) は除外
        if let alpha = info[kCGWindowAlpha as String] as? NSNumber, alpha.doubleValue <= 0 { continue }
        if bounds.width < 60 || bounds.height < 40 { continue } // 小さな断片は除外

        result.append(WindowInfo(id: CGWindowID(number.uint32Value), bounds: bounds, ownerPID: pid.int32Value))
    }
    return result
}

/// 対象ウインドウ1つだけを取得する (ドラッグ中のポーリング用。全件取得より軽い)
func window(withID id: CGWindowID) -> WindowInfo? {
    guard
        let raw = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
        let info = raw.first,
        let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
        let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
        let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
    else { return nil }
    return WindowInfo(id: id, bounds: bounds, ownerPID: pid.int32Value)
}

/// カーソルがウインドウの縁 (外側/内側 tolerance 以内) にあるか。
/// ウインドウの角は丸く、macOS は丸みに沿って四角形の頂点より内側でもリサイズを受け付けるため、
/// 角だけは縦横どちらの辺からも内側 cornerTolerance 以内なら縁とみなす
func isNearEdge(
    cgPoint point: CGPoint, of rect: CGRect, tolerance: CGFloat = 6, cornerTolerance: CGFloat = 24
) -> Bool {
    let outer = rect.insetBy(dx: -tolerance, dy: -tolerance)
    guard outer.contains(point) else { return false }
    let nearVertical = min(point.x - rect.minX, rect.maxX - point.x) <= cornerTolerance
    let nearHorizontal = min(point.y - rect.minY, rect.maxY - point.y) <= cornerTolerance
    if nearVertical && nearHorizontal { return true }
    let inner = rect.insetBy(dx: tolerance, dy: tolerance)
    // 縁の帯の中にいる = 外側の矩形には入るが、内側の矩形には入らない
    return !inner.contains(point) || rect.width <= tolerance * 2 || rect.height <= tolerance * 2
}
