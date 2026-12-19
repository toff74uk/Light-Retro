import Foundation
import ZIPFoundation

enum ConsoleArchive {
    private static func candidate(_ entry: Entry) -> Bool {
        let ext = (entry.path as NSString).pathExtension.lowercased()
        return entry.type == .file && ext != "zip" && ext != "m3u" &&
            !entry.path.split(separator: "/").contains(where: { $0.hasPrefix(".") || $0 == "__MACOSX" })
    }

    // Mixed roots used to treat every loose ZIP as an arcade set. Look at
    // directory entries only, never decompress a ROM just to build the library.
    static func detect(_ file: URL) -> GameSystem? {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= 256 * 1024 * 1024,
              let archive = try? Archive(url: file, accessMode: .read, pathEncoding: nil) else { return nil }
        var match: GameSystem?
        for (index, entry) in archive.enumerated() {
            guard index < 64, LibraryRules.safeRelativePath(entry.path) else { return nil }
            guard candidate(entry), entry.uncompressedSize <= 256 * 1024 * 1024 else { continue }
            let ext = (entry.path as NSString).pathExtension.lowercased()
            // Avoid mistaking README.md, binary chips or disc tracks for games.
            guard !["md", "bin", "cue", "ccd", "chd"].contains(ext),
                  let system = GameSystem.detect(rootName: "", relativePath: (entry.path as NSString).lastPathComponent),
                  !system.isArcade, GameSystem.recognises(entry.path, for: system) else { continue }
            guard match == nil else { return nil }
            match = system
        }
        return match
    }

    static func extract(_ file: URL, system: GameSystem, destination: URL) throws -> URL {
        let archive = try Archive(url: file, accessMode: .read)
        let entries = Array(archive.lazy.filter { candidate($0) && GameSystem.recognises($0.path, for: system) }.prefix(2))
        guard entries.count == 1, let entry = entries.first else { throw StoreError.message("This ZIP must contain one \(system.title) ROM. Extract multi-game archives in Files and add their folder.") }
        guard LibraryRules.safeRelativePath(entry.path), entry.uncompressedSize <= 256 * 1024 * 1024 else { throw StoreError.message("This ZIP contains an unsafe path or a ROM larger than 256 MB.") }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let target = destination.appendingPathComponent((entry.path as NSString).lastPathComponent)
        // Bound the actual output as well as the size advertised in the ZIP.
        try Data().write(to: target, options: .withoutOverwriting)
        do {
            let file = try FileHandle(forWritingTo: target)
            defer { try? file.close() }
            var written: UInt64 = 0
            let checksum = try archive.extract(entry) { chunk in
                written += UInt64(chunk.count)
                guard written <= entry.uncompressedSize else { throw StoreError.message("The size of the game in this ZIP is incorrect.") }
                try file.write(contentsOf: chunk)
            }
            guard written > 0, written == entry.uncompressedSize, checksum == entry.checksum else {
                throw StoreError.message("This ZIP failed its checksum. Copy it again before playing.")
            }
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        return target
    }
}
