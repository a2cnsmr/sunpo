// Sunpo
//
// 他のアプリのウインドウをマウスでリサイズするときに、
// ウインドウ全体を矩形で囲み、その中央にサイズ (幅 × 高さ) と、
// サイズの名称 (VGA、WQHD など)・アスペクト比を表示する
// メニューバー常駐ユーティリティ。
//
// 表示の仕組みは SunpoHUD (Sources/SunpoHUD) にある。

import AppKit
import SunpoHUD

// MARK: - アプリ本体

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let tracker = ResizeTracker()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        tracker.start()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.dashed", accessibilityDescription: "Sunpo")
        let menu = NSMenu()
        let aboutItem = NSMenuItem(title: "Sunpo について", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)
        let updateItem = NSMenuItem(title: "アップデートを確認…", action: #selector(checkForUpdates(_:)), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "動作中: ウインドウの縁をドラッグするとサイズを表示します", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "終了", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        item.menu = menu
        statusItem = item
    }

    @objc private func showAbout() {
        let credits = NSAttributedString(
            string: "ウインドウをマウスでリサイズしている間、ウインドウ全体を矩形で囲み、その中央にサイズ (幅 × 高さ)、サイズの名称、アスペクト比を表示するユーティリティです。",
            attributes: [.font: NSFont.systemFont(ofSize: 11)]
        )
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    // MARK: アップデートの確認 (UpdateCheck.swift)

    private var checkingForUpdates = false

    /// メニューから選んだ時だけ、GitHub の最新の正式版と比べる (自動では確認しない)
    @objc private func checkForUpdates(_ sender: Any?) {
        guard !checkingForUpdates else { return }
        checkingForUpdates = true
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        Task { @MainActor in
            defer { checkingForUpdates = false }
            let alert = NSAlert()
            do {
                switch try await UpdateChecker.check(current: current) {
                case .newer(let latest):
                    alert.messageText = "新しいバージョン \(latest.version) があります"
                    alert.informativeText = "今のバージョンは \(current ?? "?") です。リリースのページからダウンロードできます。"
                    alert.addButton(withTitle: "リリースのページを開く")
                    alert.addButton(withTitle: "閉じる")
                    NSApp.activate(ignoringOtherApps: true)
                    if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(latest.pageURL) }
                    return
                case .upToDate(let latest):
                    alert.messageText = "最新のバージョンです"
                    alert.informativeText = "今のバージョンは \(current ?? "?") です (公開中の最新の正式版は \(latest.version))。"
                case .noRelease:
                    alert.messageText = "公開中の正式版はまだありません"
                    alert.informativeText = "今のバージョンは \(current ?? "?") です。"
                }
            } catch UpdateCheckError.unknownCurrentVersion {
                alert.alertStyle = .warning
                alert.messageText = "アップデートを確認できませんでした"
                alert.informativeText = "このアプリのバージョンが分かりません。"
            } catch {
                alert.alertStyle = .warning
                alert.messageText = "アップデートを確認できませんでした"
                alert.informativeText = "GitHub に接続できませんでした。ネットワークの接続を確かめて、もう一度お試しください。"
            }
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(checkForUpdates(_:)) ? !checkingForUpdates : true
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: - 起動

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // Dockに出ないメニューバー常駐型
app.run()
