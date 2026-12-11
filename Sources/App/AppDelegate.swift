import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = AppSettingsStore()
    private let updateManager = UpdateManager()

    private var statusItem: NSStatusItem?
    private var preferencesWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let isBackgroundLaunch = CommandLine.arguments.contains("--background")

        if forwardToExistingInstanceIfNeeded(isBackground: isBackgroundLaunch) {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        installMainMenu()
        registerDistributedObservers()

        store.onSettingsChanged = { [weak self] settings in
            self?.updateStatusItemVisibility(settings.showMenuBarIcon)
        }

        updateStatusItemVisibility(store.settings.showMenuBarIcon)

        if !store.isExtensionEnabled {
            store.enableExtensionNow()
        }

        updateManager.startDailySchedule(
            settingsProvider: { [weak self] in
                self?.store.settings ?? .defaultSettings
            },
            onUpdateFound: { [weak self] release in
                self?.promptForUpdate(release: release)
            }
        )

        if !isBackgroundLaunch {
            openPreferences()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPreferences()
        return true
    }

    private func forwardToExistingInstanceIfNeeded(isBackground: Bool) -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID }
        guard !others.isEmpty else { return false }

        if !isBackground {
            DistributedNotificationCenter.default().postNotificationName(
                SharedNotifications.reopenPreferences,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        }
        return true
    }

    private func registerDistributedObservers() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(
            self,
            selector: #selector(handleReopenNotification),
            name: SharedNotifications.reopenPreferences,
            object: nil
        )
        dnc.addObserver(
            self,
            selector: #selector(handleFinderActionNotification(_:)),
            name: SharedNotifications.finderAction,
            object: nil
        )
    }

    @objc private func handleReopenNotification() {
        DispatchQueue.main.async { [weak self] in
            self?.openPreferences()
        }
    }

    @objc private func handleFinderActionNotification(_ notification: Notification) {
        guard let json = notification.object as? String,
              let data = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(FinderActionPayload.self, from: data) else {
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.executeFinderAction(payload)
        }
    }

    // MARK: - Finder Action Execution

    private func executeFinderAction(_ payload: FinderActionPayload) {
        switch payload.kind {
        case .newFile:
            guard let dirPath = payload.targetDirectory,
                  let fileType = payload.fileType else { return }
            let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
            let templatesDir = Bundle.main.resourceURL?.appendingPathComponent("Templates", isDirectory: true)
            do {
                let createdURL = try FileOperations.createNewFile(of: fileType, in: dirURL, templatesDir: templatesDir)
                NSWorkspace.shared.activateFileViewerSelecting([createdURL])
            } catch {
                showAlert(title: "新建文件失败", message: error.localizedDescription)
            }

        case .cut:
            guard !payload.itemPaths.isEmpty else { return }
            let state = CutBoardState(
                paths: payload.itemPaths,
                changeCount: NSPasteboard.general.changeCount,
                timestamp: Date().timeIntervalSince1970
            )
            SharedPaths.saveCutBoard(state)

        case .pasteMove:
            guard let dirPath = payload.targetDirectory else { return }
            let paths = !payload.itemPaths.isEmpty
                ? payload.itemPaths
                : (SharedPaths.loadCutBoard()?.paths ?? [])
            guard !paths.isEmpty else { return }

            let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
            let result = FileOperations.moveItems(paths: paths, to: dirURL)
            SharedPaths.clearCutBoard()
            if !result.failed.isEmpty {
                showAlert(
                    title: "部分文件移动失败",
                    message: "以下项目未能移动：\n\(result.failed.joined(separator: "\n"))"
                )
            }

        case .copyPath:
            guard !payload.itemPaths.isEmpty else { return }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(payload.itemPaths.joined(separator: "\n"), forType: .string)

        case .openTerminal:
            let appPath = payload.appPath ?? "/System/Applications/Utilities/Terminal.app"
            guard FileManager.default.fileExists(atPath: appPath) else {
                showAlert(title: "未找到目标应用", message: "应用路径不存在：\(appPath)")
                return
            }
            let appURL = URL(fileURLWithPath: appPath)
            let targets: [URL]
            if OpenWithApp.isTerminalLike(appPath: appPath) {
                guard let dirPath = payload.targetDirectory else { return }
                targets = [URL(fileURLWithPath: dirPath, isDirectory: true)]
            } else if !payload.itemPaths.isEmpty {
                targets = payload.itemPaths.map { URL(fileURLWithPath: $0) }
            } else if let dirPath = payload.targetDirectory {
                targets = [URL(fileURLWithPath: dirPath, isDirectory: true)]
            } else {
                return
            }
            NSWorkspace.shared.open(targets, withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }

        case .permanentDelete:
            let urls = payload.itemPaths.map { URL(fileURLWithPath: $0) }
            guard !urls.isEmpty else { return }
            confirmAndPermanentlyDelete(urls: urls)
        }
    }

    private func confirmAndPermanentlyDelete(urls: [URL]) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        if urls.count == 1 {
            alert.messageText = "确定要彻底删除「\(urls[0].lastPathComponent)」吗？"
        } else {
            alert.messageText = "确定要彻底删除这 \(urls.count) 个项目吗？"
        }
        alert.informativeText = "此操作不可撤销，文件将直接从磁盘移除，不会进入废纸篓。"

        let cancelBtn = alert.addButton(withTitle: "取消")
        cancelBtn.keyEquivalent = "\u{1b}"
        let deleteBtn = alert.addButton(withTitle: "彻底删除")
        deleteBtn.hasDestructiveAction = true
        alert.window.level = .floating

        guard alert.runModal() == .alertSecondButtonReturn else { return }

        let failures = FileOperations.permanentlyDelete(urls: urls)
        if !failures.isEmpty {
            showAlert(title: "部分项目删除失败", message: failures.joined(separator: "\n"))
        }
    }

    // MARK: - Menu Bar & Preferences

    private func updateStatusItemVisibility(_ visible: Bool) {
        if visible {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                if let btn = item.button {
                    btn.image = makeMenuBarIcon()
                    btn.toolTip = "RightClick 访达右键增强"
                }
                item.menu = buildStatusMenu()
                statusItem = item
            }
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func makeMenuBarIcon() -> NSImage {
        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        if let img = NSImage(systemSymbolName: "cursorarrow.click.2", accessibilityDescription: "RightClick")?
            .withSymbolConfiguration(cfg) {
            img.isTemplate = true
            return img
        }
        let fallback = NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        let openItem = NSMenuItem(title: "打开设置...", action: #selector(menuOpenPreferences), keyEquivalent: ",")
        openItem.target = self
        menu.addItem(openItem)

        let updateItem = NSMenuItem(title: "检查更新...", action: #selector(menuCheckForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 RightClick", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    @objc private func menuOpenPreferences() {
        openPreferences()
    }

    @objc private func menuCheckForUpdates() {
        checkForUpdatesManually()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    func openPreferences() {
        if let win = preferencesWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            store.refreshExtensionStatus()
            return
        }

        let rootView = PreferencesView(store: store) { [weak self] in
            self?.checkForUpdatesManually()
        }
        let hosting = NSHostingController(rootView: rootView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "RightClick 设置"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        preferencesWindow = win
    }

    private func checkForUpdatesManually() {
        updateManager.checkForUpdates(settings: store.settings, recordTimestamp: true) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .updateAvailable(let release):
                self.promptForUpdate(release: release)
            case .upToDate(let current, _):
                self.showAlert(title: "已是最新版本", message: "当前版本 v\(current) 已是最新。")
            case .error(let msg):
                self.showAlert(title: "检查更新失败", message: msg)
            }
        }
    }

    private func promptForUpdate(release: ReleaseInfo) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "发现新版本 v\(release.version)"
        alert.informativeText = release.notes.isEmpty
            ? "是否立即下载并更新 RightClick？"
            : "\(release.notes)\n\n是否立即下载并更新？"
        alert.addButton(withTitle: "立即更新")
        alert.addButton(withTitle: "稍后")
        if alert.runModal() == .alertFirstButtonReturn {
            updateManager.installUpdate(release: release) { [weak self] err in
                self?.showAlert(title: "更新失败", message: err)
            }
        }
    }

    private func showAlert(title: String, message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 RightClick", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 RightClick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
