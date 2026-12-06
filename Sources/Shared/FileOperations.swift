import Foundation

enum FileOperations {
    static func uniqueURL(in directory: URL, baseName: String, fileExtension: String) -> URL {
        let fm = FileManager.default
        let ext = fileExtension.isEmpty ? "" : ".\(fileExtension)"
        var candidate = directory.appendingPathComponent("\(baseName)\(ext)")
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName) \(index)\(ext)")
            index += 1
        }
        return candidate
    }

    static func uniqueURL(in directory: URL, originalName: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(originalName)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }

        let nsName = originalName as NSString
        let ext = nsName.pathExtension
        let stem = ext.isEmpty ? originalName : nsName.deletingPathExtension
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
            candidate = directory.appendingPathComponent(nextName)
            index += 1
        }
        return candidate
    }

    @discardableResult
    static func createNewFile(of type: NewFileType, in directory: URL, templatesDir: URL? = nil) throws -> URL {
        let targetURL = uniqueURL(in: directory, baseName: type.defaultBaseName, fileExtension: type.fileExtension)

        if let templatesDir {
            let templateFile = templatesDir.appendingPathComponent("template.\(type.fileExtension)")
            if FileManager.default.fileExists(atPath: templateFile.path) {
                try FileManager.default.copyItem(at: templateFile, to: targetURL)
                return targetURL
            }
        }

        // Plain text / fallback empty file
        try Data().write(to: targetURL, options: .atomic)
        return targetURL
    }

    static func moveItems(paths: [String], to targetDirectory: URL) -> (moved: Int, failed: [String]) {
        let fm = FileManager.default
        var moved = 0
        var failed: [String] = []
        let targetStdPath = targetDirectory.standardizedFileURL.path

        for path in paths {
            let srcURL = URL(fileURLWithPath: path).standardizedFileURL
            guard fm.fileExists(atPath: srcURL.path) else {
                failed.append(srcURL.lastPathComponent)
                continue
            }
            // Skip if already in target directory or moving a folder into itself
            if srcURL.deletingLastPathComponent().path == targetStdPath ||
                targetStdPath == srcURL.path ||
                targetStdPath.hasPrefix(srcURL.path + "/") {
                continue
            }
            let destURL = uniqueURL(in: targetDirectory, originalName: srcURL.lastPathComponent)
            do {
                try fm.moveItem(at: srcURL, to: destURL)
                moved += 1
            } catch {
                failed.append(srcURL.lastPathComponent)
            }
        }
        return (moved, failed)
    }

    static func permanentlyDelete(urls: [URL]) -> [String] {
        let fm = FileManager.default
        var failed: [String] = []
        for url in urls {
            do {
                try fm.removeItem(at: url)
            } catch {
                failed.append("\(url.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        return failed
    }
}
