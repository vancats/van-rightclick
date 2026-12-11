import Foundation

enum NewFileType: String, CaseIterable, Codable, Identifiable, Sendable {
    case txt
    case md
    case docx
    case xlsx
    case pptx
    case wps
    case et
    case dps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .txt: return "TXT"
        case .md: return "Markdown"
        case .docx: return "Word"
        case .xlsx: return "Excel"
        case .pptx: return "PPT"
        case .wps: return "WPS 文字"
        case .et: return "WPS 表格"
        case .dps: return "WPS 演示"
        }
    }

    var fileExtension: String { rawValue }

    var defaultBaseName: String { "未命名" }
}

struct OpenWithApp: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var appPath: String
    var isEnabled: Bool

    static let knownPresets: [(name: String, path: String, defaultEnabled: Bool)] = [
        ("终端", "/System/Applications/Utilities/Terminal.app", true),
        ("Rex", "/Applications/Rex.app", true),
        ("VS Code", "/Applications/Visual Studio Code.app", true),
        ("Antigravity", "/Applications/Antigravity.app", true),
        ("Qoder", "/Applications/Qoder.app", true),
        ("Cursor", "/Applications/Cursor.app", true),
        ("iTerm", "/Applications/iTerm.app", true),
        ("Warp", "/Applications/Warp.app", true),
        ("Ghostty", "/Applications/Ghostty.app", true),
        ("Zed", "/Applications/Zed.app", true),
        ("Windsurf", "/Applications/Windsurf.app", true),
        ("Trae", "/Applications/Trae.app", true),
    ]

    static func detectInstalledPresets() -> [OpenWithApp] {
        let fm = FileManager.default
        var list: [OpenWithApp] = []
        for preset in knownPresets where fm.fileExists(atPath: preset.path) {
            list.append(OpenWithApp(
                id: preset.path,
                name: preset.name,
                appPath: preset.path,
                isEnabled: preset.defaultEnabled
            ))
        }
        if list.isEmpty {
            list.append(OpenWithApp(
                id: "/System/Applications/Utilities/Terminal.app",
                name: "终端",
                appPath: "/System/Applications/Utilities/Terminal.app",
                isEnabled: true
            ))
        }
        return list
    }

    static func isTerminalLike(appPath: String) -> Bool {
        let lower = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent.lowercased()
        let terminals: Set<String> = ["terminal", "iterm", "iterm2", "warp", "ghostty", "rex", "kitty", "alacritty", "wezterm", "hyper"]
        return terminals.contains(lower)
    }
}

struct AppSettings: Codable, Equatable, Sendable {
    var showMenuBarIcon: Bool = true
    var launchAtLogin: Bool = false
    var autoCheckUpdates: Bool = true
    var updateRepo: String = "vancats/van-rightclick"

    // 右键菜单功能开关
    var enableNewFile: Bool = true
    var enabledNewFileTypes: [NewFileType] = NewFileType.allCases
    var enablePermanentDelete: Bool = true
    var enableOpenTerminal: Bool = true
    var openWithApps: [OpenWithApp] = OpenWithApp.detectInstalledPresets()
    var enableCut: Bool = true
    var enableCopyPath: Bool = true

    static let defaultSettings = AppSettings()

    enum CodingKeys: String, CodingKey {
        case showMenuBarIcon
        case launchAtLogin
        case autoCheckUpdates
        case updateRepo
        case enableNewFile
        case enabledNewFileTypes
        case enablePermanentDelete
        case enableOpenTerminal
        case openWithApps
        case enableCut
        case enableCopyPath
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        autoCheckUpdates = try c.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? true
        updateRepo = try c.decodeIfPresent(String.self, forKey: .updateRepo) ?? "vancats/van-rightclick"
        enableNewFile = try c.decodeIfPresent(Bool.self, forKey: .enableNewFile) ?? true
        enabledNewFileTypes = try c.decodeIfPresent([NewFileType].self, forKey: .enabledNewFileTypes) ?? NewFileType.allCases
        enablePermanentDelete = try c.decodeIfPresent(Bool.self, forKey: .enablePermanentDelete) ?? true
        enableOpenTerminal = try c.decodeIfPresent(Bool.self, forKey: .enableOpenTerminal) ?? true
        openWithApps = try c.decodeIfPresent([OpenWithApp].self, forKey: .openWithApps) ?? OpenWithApp.detectInstalledPresets()
        enableCut = try c.decodeIfPresent(Bool.self, forKey: .enableCut) ?? true
        enableCopyPath = try c.decodeIfPresent(Bool.self, forKey: .enableCopyPath) ?? true
    }

    func isFileTypeEnabled(_ type: NewFileType) -> Bool {
        enabledNewFileTypes.contains(type)
    }

    mutating func setFileType(_ type: NewFileType, enabled: Bool) {
        if enabled {
            if !enabledNewFileTypes.contains(type) {
                enabledNewFileTypes.append(type)
                enabledNewFileTypes.sort {
                    (NewFileType.allCases.firstIndex(of: $0) ?? 0) <
                    (NewFileType.allCases.firstIndex(of: $1) ?? 0)
                }
            }
        } else {
            enabledNewFileTypes.removeAll { $0 == type }
        }
    }
}

struct CutBoardState: Codable, Equatable, Sendable {
    var paths: [String]
    var changeCount: Int
    var timestamp: TimeInterval
}

enum FinderActionKind: String, Codable, Sendable {
    case newFile
    case cut
    case pasteMove
    case copyPath
    case openTerminal
    case permanentDelete
}

struct FinderActionPayload: Codable, Sendable {
    var kind: FinderActionKind
    var targetDirectory: String?
    var itemPaths: [String]
    var fileType: NewFileType?
    var appPath: String? = nil
}

enum SharedNotifications {
    static let reopenPreferences = Notification.Name("me.vancats.rightclick.openPreferences")
    static let finderAction = Notification.Name("me.vancats.rightclick.finderAction")
    static let settingsUpdated = Notification.Name("me.vancats.rightclick.settingsUpdated")
    static let cutBoardUpdated = Notification.Name("me.vancats.rightclick.cutBoardUpdated")
}

enum SharedPaths {
    static var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static var appSupportDirectory: URL {
        realHomeDirectory.appendingPathComponent("Library/Application Support/RightClick", isDirectory: true)
    }

    static var settingsURL: URL {
        appSupportDirectory.appendingPathComponent("settings.json")
    }

    static var cutBoardURL: URL {
        appSupportDirectory.appendingPathComponent("cutboard.json")
    }

    static func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return .defaultSettings
        }
        return decoded
    }

    static func saveSettings(_ settings: AppSettings) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: appSupportDirectory.path) {
            try fm.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        try data.write(to: settingsURL, options: .atomic)
        if let json = String(data: data, encoding: .utf8) {
            DistributedNotificationCenter.default().postNotificationName(
                SharedNotifications.settingsUpdated,
                object: json,
                userInfo: nil,
                deliverImmediately: true
            )
        }
    }

    static func loadCutBoard() -> CutBoardState? {
        guard let data = try? Data(contentsOf: cutBoardURL),
              let decoded = try? JSONDecoder().decode(CutBoardState.self, from: data) else {
            return nil
        }
        return decoded
    }

    static func saveCutBoard(_ state: CutBoardState) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: appSupportDirectory.path) {
            try? fm.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        }
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: cutBoardURL, options: .atomic)
            if let json = String(data: data, encoding: .utf8) {
                DistributedNotificationCenter.default().postNotificationName(
                    SharedNotifications.cutBoardUpdated,
                    object: json,
                    userInfo: nil,
                    deliverImmediately: true
                )
            }
        }
    }

    static func clearCutBoard() {
        try? FileManager.default.removeItem(at: cutBoardURL)
        DistributedNotificationCenter.default().postNotificationName(
            SharedNotifications.cutBoardUpdated,
            object: "",
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
