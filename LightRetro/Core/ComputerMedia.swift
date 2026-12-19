import Foundation

/// The home computer cores can write to their input images. Give each player a
/// writable copy so a high score or disk save never modifies the original.
enum ComputerMedia {
    static func prepare(_ source: URL, root: URL, system: GameSystem, saves: URL) throws -> URL {
        let fm = FileManager.default
        let resolvedSaves = saves.resolvingSymlinksInPath().standardizedFileURL
        let directory = resolvedSaves.appendingPathComponent("Disks", isDirectory: true)
        let base = resolvedSaves.pathComponents
        let parent = source.deletingLastPathComponent().standardizedFileURL.pathComponents
        let limit = 64 * 1024 * 1024
        guard system.isComputer, GameSystem.recognises(source.lastPathComponent, for: system),
              source.pathExtension.lowercased() != "zip" else { throw DiskPlaylist.Failure.invalid }
        try DiskPlaylist.checkFile(source, inside: root, limit: limit)

        // Keep nested paths distinct even when several disks are called "side.adf".
        // Normalise extensions for cores that compare them case-sensitively.
        func destination(_ file: URL) throws -> URL {
            let relative = file.standardizedFileURL.pathComponents.dropFirst(parent.count).joined(separator: "/")
            let path = (relative as NSString).deletingPathExtension + "." + file.pathExtension.lowercased()
            let target = directory.appendingPathComponent(path)
            guard LibraryRules.safeRelativePath(path), path.rangeOfCharacter(from: .controlCharacters) == nil,
                  !path.contains(":"), !path.contains("|"), !path.contains("#"), !path.contains("\""),
                  target.path.utf8.count < 510,
                  target.resolvingSymlinksInPath().standardizedFileURL.pathComponents == base + ["Disks"] + path.components(separatedBy: "/")
            else { throw DiskPlaylist.Failure.invalid }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            return target
        }

        func workingCopy(_ original: URL) throws -> URL {
            let target = try destination(original)
            if fm.fileExists(atPath: target.path) {
                try DiskPlaylist.checkFile(target, inside: directory, limit: limit)
            } else {
                let data = try Data(contentsOf: original, options: .mappedIfSafe)
                try data.write(to: target, options: .atomic)
            }
            return target
        }

        guard source.pathExtension.lowercased() == "m3u" else { return try workingCopy(source) }
        let playlist = try DiskPlaylist(file: source, root: root, expected: system)
        let target = try destination(source)
        let lines = try playlist.disks.map { disk -> String in
            let copy = try workingCopy(disk.file)
            let path = copy.pathComponents.dropFirst(directory.pathComponents.count).joined(separator: "/")
            return path + "|" + disk.label
        }
        // Generate only known-safe entries. Re-read the source at launch in case
        // the playlist or a symlink changed since the last folder scan.
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: target, options: .atomic)
        return target
    }
}
