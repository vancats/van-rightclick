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
