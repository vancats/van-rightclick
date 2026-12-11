import Foundation

@main
enum TestRunner {
    static func main() {
        do {
            try testSettingsRoundTrip()
            try testFileCreationAndCollision()
            try testMoveAndPermanentDelete()
            try testUpdateManifestParsing()
            print("All RightClick unit tests passed!")
        } catch {
            fputs("Test failed: \(error)\n", stderr)
            exit(1)
        }
    }

    static func assertTrue(_ cond: Bool, _ msg: String) throws {
        if !cond {
            throw NSError(domain: "RightClickTests", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    static func testSettingsRoundTrip() throws {
        var s = AppSettings.defaultSettings
        try assertTrue(s.enableNewFile && s.enablePermanentDelete && s.enableOpenTerminal && s.enableCut && s.enableCopyPath, "defaults enabled")
        try assertTrue(s.enabledNewFileTypes.count == 8, "8 file types by default")

        s.setFileType(.pptx, enabled: false)
        try assertTrue(!s.isFileTypeEnabled(.pptx), "pptx disabled")
        s.setFileType(.pptx, enabled: true)
        try assertTrue(s.enabledNewFileTypes == NewFileType.allCases, "canonical order preserved")

        s.enablePermanentDelete = false
        s.openWithApps.append(OpenWithApp(id: "/Applications/Qoder.app", name: "Qoder", appPath: "/Applications/Qoder.app", isEnabled: true))
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        try assertTrue(decoded == s, "round-trip equal")
        try assertTrue(OpenWithApp.isTerminalLike(appPath: "/Applications/Rex.app"), "Rex is terminal-like")
        try assertTrue(!OpenWithApp.isTerminalLike(appPath: "/Applications/Visual Studio Code.app"), "VS Code is editor")
    }

    static func testFileCreationAndCollision() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("RightClickTest-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        let f1 = try FileOperations.createNewFile(of: .txt, in: tmp)
        let f2 = try FileOperations.createNewFile(of: .txt, in: tmp)
        let f3 = try FileOperations.createNewFile(of: .md, in: tmp)

        try assertTrue(f1.lastPathComponent == "未命名.txt", "first txt name")
        try assertTrue(f2.lastPathComponent == "未命名 2.txt", "second txt collision name")
        try assertTrue(f3.lastPathComponent == "未命名.md", "md name")
        try assertTrue(fm.fileExists(atPath: f1.path) && fm.fileExists(atPath: f2.path) && fm.fileExists(atPath: f3.path), "files created")
    }

    static func testMoveAndPermanentDelete() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("RightClickMoveTest-\(UUID().uuidString)", isDirectory: true)
        let dirA = tmp.appendingPathComponent("A", isDirectory: true)
        let dirB = tmp.appendingPathComponent("B", isDirectory: true)
        try fm.createDirectory(at: dirA, withIntermediateDirectories: true)
        try fm.createDirectory(at: dirB, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        let src = dirA.appendingPathComponent("demo.txt")
        let existingInB = dirB.appendingPathComponent("demo.txt")
        try Data("src".utf8).write(to: src)
        try Data("existing".utf8).write(to: existingInB)

        let moveResult = FileOperations.moveItems(paths: [src.path], to: dirB)
        try assertTrue(moveResult.moved == 1 && moveResult.failed.isEmpty, "moved 1 item")
        try assertTrue(!fm.fileExists(atPath: src.path), "source removed")
        let renamedDest = dirB.appendingPathComponent("demo 2.txt")
        try assertTrue(fm.fileExists(atPath: renamedDest.path), "collision renamed in dest")

        let delFailures = FileOperations.permanentlyDelete(urls: [existingInB, renamedDest])
        try assertTrue(delFailures.isEmpty, "permanent delete succeeded")
        try assertTrue(!fm.fileExists(atPath: existingInB.path) && !fm.fileExists(atPath: renamedDest.path), "deleted from disk")
    }

    static func testUpdateManifestParsing() throws {
        let json = """
        {
          "version": "v0.2.0",
          "tag": "v0.2.0",
          "notes": "优化体验",
          "zipUrl": "https://github.com/vancats/van-rightclick/releases/download/v0.2.0/RightClick.zip",
          "sha256": "ABCDEF"
        }
        """
        let info = UpdateManager.parseManifest(data: Data(json.utf8))
        try assertTrue(info != nil, "manifest parsed")
        try assertTrue(info?.version == "0.2.0", "stripped v prefix")
        try assertTrue(info?.sha256 == "abcdef", "lowercased sha256")
        try assertTrue(UpdateManager.compareVersions("0.1.0", "0.2.0") == .orderedAscending, "version ascending")
        try assertTrue(UpdateManager.compareVersions("0.2.0", "0.2.0") == .orderedSame, "version equal")
    }
}
