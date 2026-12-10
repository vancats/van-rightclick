import AppKit
import FinderSync
import Foundation

@objc(FinderSync)
final class FinderSync: FIFinderSync {
    private static let hostBundleID = "me.vancats.rightclick"

    private var cachedSettings: AppSettings = SharedPaths.loadSettings()
    private var cachedCutBoard: CutBoardState? = SharedPaths.loadCutBoard()

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(
            self,
            selector: #selector(handleSettingsUpdated(_:)),
            name: SharedNotifications.settingsUpdated,
            object: nil
        )
        dnc.addObserver(
            self,
            selector: #selector(handleCutBoardUpdated(_:)),
            name: SharedNotifications.cutBoardUpdated,
            object: nil
        )
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func handleSettingsUpdated(_ notification: Notification) {
        guard let json = notification.object as? String,
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return
        }
        cachedSettings = decoded
    }

    @objc private func handleCutBoardUpdated(_ notification: Notification) {
        guard let json = notification.object as? String else { return }
        if json.isEmpty {
            cachedCutBoard = nil
            return
        }
        if let data = json.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(CutBoardState.self, from: data) {
            cachedCutBoard = decoded
        }
    }

    private func currentSettings() -> AppSettings {
        if FileManager.default.isReadableFile(atPath: SharedPaths.settingsURL.path),
           let data = try? Data(contentsOf: SharedPaths.settingsURL),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            cachedSettings = decoded
        }
        return cachedSettings
    }

    private func activeCutBoard() -> CutBoardState? {
        if FileManager.default.isReadableFile(atPath: SharedPaths.cutBoardURL.path) {
            if let data = try? Data(contentsOf: SharedPaths.cutBoardURL),
               let decoded = try? JSONDecoder().decode(CutBoardState.self, from: data) {
                cachedCutBoard = decoded
            }
        } else if !FileManager.default.fileExists(atPath: SharedPaths.cutBoardURL.path),
                  FileManager.default.isReadableFile(atPath: SharedPaths.appSupportDirectory.path) {
            cachedCutBoard = nil
        }

        guard let state = cachedCutBoard else { return nil }
        guard state.changeCount == NSPasteboard.general.changeCount else {
            cachedCutBoard = nil
            return nil
        }
        guard !state.paths.isEmpty else { return nil }
        return state
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForContainer || menuKind == .contextualMenuForItems else {
            return nil
        }

        let settings = currentSettings()
        let selectedItems = FIFinderSyncController.default().selectedItemURLs() ?? []
        let targetURL = FIFinderSyncController.default().targetedURL()
        let dir = targetDirectory(preferSelectedFolder: true)

        let menu = NSMenu(title: "")

        // 1. 新建文件（仅剩 1 项时直接平铺在一级菜单）
        if settings.enableNewFile && !settings.enabledNewFileTypes.isEmpty && dir != nil {
            if settings.enabledNewFileTypes.count == 1, let onlyType = settings.enabledNewFileTypes.first {
                let singleItem = NSMenuItem(title: "新建 \(onlyType.title)", action: #selector(handleNewFile(_:)), keyEquivalent: "")
                singleItem.target = self
                singleItem.tag = menuTag(for: onlyType)
                singleItem.image = MenuIconFactory.symbolIcon("doc.badge.plus", fallback: "doc")
                menu.addItem(singleItem)
            } else {
                let newFileItem = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
                newFileItem.image = MenuIconFactory.symbolIcon("doc.badge.plus", fallback: "doc")
                let subMenu = NSMenu(title: "新建文件")
                for fileType in settings.enabledNewFileTypes {
                    let item = NSMenuItem(title: fileType.title, action: #selector(handleNewFile(_:)), keyEquivalent: "")
                    item.target = self
                    item.tag = menuTag(for: fileType)
                    item.image = MenuIconFactory.fileTypeIcon(for: fileType)
                    subMenu.addItem(item)
                }
                newFileItem.submenu = subMenu
                menu.addItem(newFileItem)
            }
        }

        // 2. 剪切 & 粘贴到此位置（移动）
        if settings.enableCut {
            if menuKind == .contextualMenuForItems && !selectedItems.isEmpty {
                let cutItem = NSMenuItem(title: "剪切", action: #selector(handleCut(_:)), keyEquivalent: "")
                cutItem.target = self
                cutItem.image = MenuIconFactory.symbolIcon("scissors")
                menu.addItem(cutItem)
            }

            if let cutState = activeCutBoard(), dir != nil {
                let pasteTitle = cutState.paths.count == 1
                    ? "粘贴到此位置（移动）"
                    : "粘贴 \(cutState.paths.count) 项到此位置（移动）"
                let pasteItem = NSMenuItem(title: pasteTitle, action: #selector(handlePasteMovedItems(_:)), keyEquivalent: "")
                pasteItem.target = self
                pasteItem.image = MenuIconFactory.symbolIcon("doc.on.clipboard.fill", fallback: "doc.on.clipboard")
                menu.addItem(pasteItem)
            }
        }

        // 3. 拷贝路径
        if settings.enableCopyPath {
            let hasTarget = (menuKind == .contextualMenuForItems && !selectedItems.isEmpty) || targetURL != nil
            if hasTarget {
                let copyItem = NSMenuItem(title: "拷贝路径", action: #selector(handleCopyPath(_:)), keyEquivalent: "")
                copyItem.target = self
                copyItem.image = MenuIconFactory.symbolIcon("link", fallback: "doc.on.doc")
                menu.addItem(copyItem)
            }
        }

        // 4. 进入终端
        if settings.enableOpenTerminal && dir != nil {
            let termItem = NSMenuItem(title: "进入终端", action: #selector(handleOpenTerminal(_:)), keyEquivalent: "")
            termItem.target = self
            termItem.image = MenuIconFactory.symbolIcon("apple.terminal", fallback: "terminal")
            menu.addItem(termItem)
        }

        // 5. 彻底删除
        if settings.enablePermanentDelete && menuKind == .contextualMenuForItems && !selectedItems.isEmpty {
            let deleteItem = NSMenuItem(title: "彻底删除", action: #selector(handlePermanentDelete(_:)), keyEquivalent: "")
            deleteItem.target = self
            deleteItem.image = MenuIconFactory.symbolIcon("trash.slash", fallback: "trash")
            menu.addItem(deleteItem)
        }

        return menu.items.isEmpty ? nil : menu
    }

    // MARK: - Actions

    private static let fileTypeTagOffset = 100

    private func menuTag(for fileType: NewFileType) -> Int {
        Self.fileTypeTagOffset + (NewFileType.allCases.firstIndex(of: fileType) ?? 0)
    }

    private func resolveFileType(from sender: NSMenuItem) -> NewFileType? {
        // FinderSync XPC drops representedObject; resolve via tag first, then title fallback.
        let index = sender.tag - Self.fileTypeTagOffset
        if index >= 0 && index < NewFileType.allCases.count {
            return NewFileType.allCases[index]
        }
        return NewFileType.allCases.first {
            $0.title == sender.title || "新建 \($0.title)" == sender.title
        }
    }

    @objc private func handleNewFile(_ sender: NSMenuItem) {
        guard let fileType = resolveFileType(from: sender),
              let dir = targetDirectory(preferSelectedFolder: true) else {
            return
        }
        dispatchToHost(FinderActionPayload(
            kind: .newFile,
            targetDirectory: dir.path,
            itemPaths: [],
            fileType: fileType
        ))
    }

    @objc private func handleCut(_ sender: NSMenuItem) {
        let items = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !items.isEmpty else { return }

        // Put URLs on pasteboard immediately so changeCount is accurate
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(items as [NSURL])
        let state = CutBoardState(
            paths: items.map(\.path),
            changeCount: pb.changeCount,
            timestamp: Date().timeIntervalSince1970
        )
        cachedCutBoard = state

        dispatchToHost(FinderActionPayload(
            kind: .cut,
            targetDirectory: nil,
            itemPaths: items.map(\.path),
            fileType: nil
        ))
    }

    @objc private func handlePasteMovedItems(_ sender: NSMenuItem) {
        guard let dir = targetDirectory(preferSelectedFolder: true) else { return }
        let paths = activeCutBoard()?.paths ?? []
        cachedCutBoard = nil
        dispatchToHost(FinderActionPayload(
            kind: .pasteMove,
            targetDirectory: dir.path,
            itemPaths: paths,
            fileType: nil
        ))
    }

    @objc private func handleCopyPath(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let urls: [URL]
        if !selected.isEmpty {
            urls = selected
        } else if let target = FIFinderSyncController.default().targetedURL() {
            urls = [target]
        } else {
            return
        }

        let text = urls.map(\.path).joined(separator: "\n")
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    @objc private func handleOpenTerminal(_ sender: NSMenuItem) {
        guard let dir = targetDirectory(preferSelectedFolder: true) else { return }
        dispatchToHost(FinderActionPayload(
            kind: .openTerminal,
            targetDirectory: dir.path,
            itemPaths: [],
            fileType: nil
        ))
    }

    @objc private func handlePermanentDelete(_ sender: NSMenuItem) {
        let items = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !items.isEmpty else { return }
        dispatchToHost(FinderActionPayload(
            kind: .permanentDelete,
            targetDirectory: nil,
            itemPaths: items.map(\.path),
            fileType: nil
        ))
    }

    // MARK: - Host IPC

    private func dispatchToHost(_ payload: FinderActionPayload) {
        guard let data = try? JSONEncoder().encode(payload),
              let json = String(data: data, encoding: .utf8) else {
            return
        }

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.hostBundleID)
        if !running.isEmpty {
            postAction(json)
            return
        }

        // Launch container host app silently, then deliver the action
        let hostAppURL = Bundle.main.bundleURL
            .deletingLastPathComponent() // PlugIns
            .deletingLastPathComponent() // Contents
            .deletingLastPathComponent() // RightClick.app
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.arguments = ["--background"]
        NSWorkspace.shared.openApplication(at: hostAppURL, configuration: config) { [weak self] _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self?.postAction(json)
            }
        }
    }

    private func postAction(_ json: String) {
        DistributedNotificationCenter.default().postNotificationName(
            SharedNotifications.finderAction,
            object: json,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    // MARK: - Helpers

    private func targetDirectory(preferSelectedFolder: Bool) -> URL? {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        if preferSelectedFolder && selected.count == 1 {
            if let values = try? selected[0].resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
               values.isDirectory == true,
               values.isPackage != true {
                return selected[0]
            }
        }
        if let targeted = FIFinderSyncController.default().targetedURL() {
            return targeted
        }
        if let first = selected.first {
            return first.deletingLastPathComponent()
        }
        return nil
    }
}
