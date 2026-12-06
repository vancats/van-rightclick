import AppKit
import Combine
import Foundation

enum LaunchAtLoginStore {
    static let label = "me.vancats.rightclick"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static func isEnabled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) throws {
        let fm = FileManager.default
        let uid = getuid()
        if enabled {
            let dir = plistURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            let execPath = Bundle.main.executablePath ?? "/Applications/RightClick.app/Contents/MacOS/RightClick"
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": [execPath],
                "RunAtLoad": true,
                "KeepAlive": ["SuccessfulExit": false],
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)

            runLaunchctl(["bootout", "gui/\(uid)/\(label)"])
            Thread.sleep(forTimeInterval: 1.0)
            runLaunchctl(["bootstrap", "gui/\(uid)", plistURL.path])
        } else {
            runLaunchctl(["bootout", "gui/\(uid)/\(label)"])
            if fm.fileExists(atPath: plistURL.path) {
                try fm.removeItem(at: plistURL)
            }
        }
    }

    @discardableResult
    private static func runLaunchctl(_ args: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = args
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        try? proc.run()
        proc.waitUntilExit()
        return proc.terminationStatus
    }
}

enum FinderExtensionManager {
    static let extensionBundleID = "me.vancats.rightclick.finder-sync"

    static func isExtensionEnabled() -> Bool {
        let output = runPluginKit(["-m", "-v", "-i", extensionBundleID])
        for line in output.split(separator: "\n") {
            let s = String(line)
            if s.contains(extensionBundleID) {
                return s.trimmingCharacters(in: .whitespaces).hasPrefix("+")
            }
        }
        return false
    }

    static func registerAndEnableExtension() {
        if let appexURL = Bundle.main.builtInPlugInsURL?.appendingPathComponent("RightClickFinderSync.appex"),
           FileManager.default.fileExists(atPath: appexURL.path) {
            _ = runPluginKit(["-a", appexURL.path])
        }
        _ = runPluginKit(["-e", "use", "-i", extensionBundleID])
    }

    static func openExtensionsSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.FinderSync",
            "x-apple.systempreferences:com.apple.ExtensionsPreferences",
        ]
        for str in urls {
            if let url = URL(string: str), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    private static func runPluginKit(_ args: [String]) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}

@MainActor
final class AppSettingsStore: ObservableObject {
    @Published var settings: AppSettings
    @Published var isExtensionEnabled: Bool = false
    @Published var statusMessage: String = ""

    var onSettingsChanged: ((AppSettings) -> Void)?

    init() {
        var loaded = SharedPaths.loadSettings()
        loaded.launchAtLogin = LaunchAtLoginStore.isEnabled()
        self.settings = loaded
        self.isExtensionEnabled = FinderExtensionManager.isExtensionEnabled()
        // Ensure settings.json exists so FinderSync immediately sees defaults
        try? SharedPaths.saveSettings(loaded)
    }

    func update(_ mutate: (inout AppSettings) -> Void) {
        var next = settings
        mutate(&next)
        guard next != settings else { return }

        if next.launchAtLogin != settings.launchAtLogin {
            do {
                try LaunchAtLoginStore.setEnabled(next.launchAtLogin)
            } catch {
                statusMessage = "开机自启设置失败：\(error.localizedDescription)"
                next.launchAtLogin = settings.launchAtLogin
            }
        }

        settings = next
        do {
            try SharedPaths.saveSettings(next)
            statusMessage = ""
        } catch {
            statusMessage = "保存配置失败：\(error.localizedDescription)"
        }
        onSettingsChanged?(next)
    }

    func refreshExtensionStatus() {
        isExtensionEnabled = FinderExtensionManager.isExtensionEnabled()
    }

    func enableExtensionNow() {
        FinderExtensionManager.registerAndEnableExtension()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.refreshExtensionStatus()
        }
    }
}
