// ウインドウのサイズに対応する名称 (VGA、WQHD など) とアスペクト比

import Foundation

struct NamedSize {
    let width: Int
    let height: Int
    let name: String
    /// 約分した値と違う呼び方が一般的な場合だけ指定する (例: 1366 × 768 は 16:9)
    let ratio: String?

    init(_ width: Int, _ height: Int, _ name: String, ratio: String? = nil) {
        self.width = width
        self.height = height
        self.name = name
        self.ratio = ratio
    }
}

let namedSizes: [NamedSize] = [
    NamedSize(320, 240, "QVGA"),
    NamedSize(400, 240, "WQVGA"),
    NamedSize(480, 320, "HVGA"),
    NamedSize(640, 360, "nHD"),
    NamedSize(640, 480, "VGA"),
    NamedSize(800, 480, "WVGA"),
    NamedSize(854, 480, "FWVGA", ratio: "16:9"),
    NamedSize(800, 600, "SVGA"),
    NamedSize(960, 540, "qHD"),
    NamedSize(1024, 600, "WSVGA"),
    NamedSize(1024, 768, "XGA"),
    NamedSize(1152, 864, "XGA+"),
    NamedSize(1280, 720, "HD"),
    NamedSize(1280, 768, "WXGA"),
    NamedSize(1280, 800, "WXGA"),
    NamedSize(1280, 960, "Quad-VGA"),
    NamedSize(1280, 1024, "SXGA"),
    NamedSize(1360, 768, "FWXGA", ratio: "16:9"),
    NamedSize(1366, 768, "FWXGA", ratio: "16:9"),
    NamedSize(1400, 1050, "SXGA+"),
    NamedSize(1440, 900, "WXGA+"),
    NamedSize(1600, 900, "HD+"),
    NamedSize(1600, 1200, "UXGA"),
    NamedSize(1680, 1050, "WSXGA+"),
    NamedSize(1920, 1080, "FHD"),
    NamedSize(1920, 1200, "WUXGA"),
    NamedSize(2048, 1536, "QXGA"),
    NamedSize(2560, 1080, "UWFHD", ratio: "21:9"),
    NamedSize(2560, 1440, "WQHD"),
    NamedSize(2560, 1600, "WQXGA"),
    NamedSize(2560, 2048, "QSXGA"),
    NamedSize(3200, 1800, "QHD+"),
    NamedSize(3440, 1440, "UWQHD", ratio: "21:9"),
    NamedSize(3840, 1080, "DFHD"),
    NamedSize(3840, 1600, "UWQHD+"),
    NamedSize(3840, 2160, "4K UHD"),
    NamedSize(3840, 2400, "WQUXGA"),
    NamedSize(4096, 2160, "DCI 4K", ratio: "17:9"),
    NamedSize(5120, 1440, "DQHD"),
    NamedSize(5120, 2160, "5K2K", ratio: "21:9"),
    NamedSize(5120, 2880, "5K"),
    NamedSize(7680, 4320, "8K UHD"),

    // 往年のパソコンの画面モード
    NamedSize(640, 400, "PC-9801"),
    NamedSize(1120, 750, "PC-9801(High)"),
    NamedSize(768, 512, "X68k"),
    NamedSize(512, 512, "X68k"),
    NamedSize(512, 256, "X68k"),
    NamedSize(256, 256, "X68k"),
]

/// アスペクト比。約分して小さな整数になれば「4:3」、ならなければ「1.30:1」(縦長は「1:1.30」) の形で返す
func aspectRatioText(width: Int, height: Int) -> String {
    guard width > 0, height > 0 else { return "-" }
    var (a, b) = (width, height)
    while b != 0 { (a, b) = (b, a % b) }
    let (w, h) = (width / a, height / a)
    // 8:5 は 16:10 と呼ぶのが一般的
    if (w, h) == (8, 5) { return "16:10" }
    if (w, h) == (5, 8) { return "10:16" }
    if max(w, h) <= 32 { return "\(w):\(h)" }
    let long = String(format: "%.2f", Double(max(w, h)) / Double(min(w, h)))
    return w >= h ? "\(long):1" : "1:\(long)"
}

/// 「XGA (4:3)」の形の文字列。名称のないサイズは「- (1:1)」のようになる
func sizeDescription(width: Int, height: Int) -> String {
    let named = namedSizes.first { $0.width == width && $0.height == height }
    let ratio = named?.ratio ?? aspectRatioText(width: width, height: height)
    return "\(named?.name ?? "-") (\(ratio))"
}
