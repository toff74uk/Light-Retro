import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

struct FolderScanResult {
    var games: [Game]
    var ignored: Int
}

/// Only plain floppy lists are accepted. PUAE and VICE also understand commands,
/// absolute paths and archive syntax, so never pass a provider's M3U to a core.
struct DiskPlaylist {
    struct Disk {
        let file: URL
        let label: String
    }
    let system: GameSystem
    let disks: [Disk]
    enum Failure: LocalizedError {
        case invalid, inaccessible(String)
        var errorDescription: String? {
            switch self {
            case .invalid: return "Use a UTF-8 M3U with up to 20 disks for one system. List one relative disk path per line, with an optional |label."
            case .inaccessible(let name): return "Cannot open \(name). Keep each disk inside the linked folder, available offline, with no symbolic links."
            }
        }
    }
    static func checkFile(_ file: URL, inside root: URL, limit: Int) throws {
        let base = root.standardizedFileURL.pathComponents
        let parts = file.standardizedFileURL.pathComponents
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard parts.starts(with: base), parts.count > base.count,
              file.resolvingSymlinksInPath().standardizedFileURL.pathComponents == resolved + parts.dropFirst(base.count),
              let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize, size > 0, size <= limit else {
            throw Failure.inaccessible(file.lastPathComponent)
        }
    }

    init(file: URL, root: URL, expected: GameSystem?) throws {
        try Self.checkFile(file, inside: root, limit: 32_768)
        guard let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8) else { throw Failure.invalid }
        let directory = file.deletingLastPathComponent()
        var list: [Disk] = [], selected = expected
        for raw in text.drop(while: { $0 == "\u{FEFF}" }).split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                if line.uppercased().hasPrefix("#COMMAND:") || line.uppercased().hasPrefix("#SAVEDISK:") { throw Failure.invalid }
                continue
            }
            let fields = line.components(separatedBy: "|")
            let path = fields[0].trimmingCharacters(in: .whitespaces)
            let ext = (path as NSString).pathExtension.lowercased()
            guard list.count < 20, fields.count <= 2, LibraryRules.safeRelativePath(path),
                  line.rangeOfCharacter(from: .controlCharacters) == nil,
                  !path.contains(":"), !path.contains("#"),
                  let system = [GameSystem.amiga, .c64].first(where: { $0.diskExtensions.contains(ext) }),
                  selected == nil || selected == system, GameSystem.recognises(path, for: system) else { throw Failure.invalid }
            let disk = directory.appendingPathComponent(path).standardizedFileURL
            try Self.checkFile(disk, inside: directory, limit: 16 * 1024 * 1024)
            let label = fields.count == 2 ? fields[1] : disk.deletingPathExtension().lastPathComponent
            guard label.utf8.count <= 255 else { throw Failure.invalid }
            list.append(Disk(file: disk, label: label))
            selected = system
        }
        guard let selected, !list.isEmpty else { throw Failure.invalid }
        system = selected
        disks = list
    }
}

enum FolderScanner {
    static func scan(folder: GameFolder, root: URL, catalogue: GameCatalogue = .shared) throws -> FolderScanResult {
        let fm = FileManager.default
        #if canImport(Darwin)
        let access = root.startAccessingSecurityScopedResource()
        defer { if access { root.stopAccessingSecurityScopedResource() } }
        #endif
        var failure: Error?
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey]
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles], errorHandler: { _, error in failure = error; return false }) else {
            throw NSError(domain: "FolderScanner", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not open this folder. Choose it again in Files."])
        }
        var games: [Game] = [], lists: [URL] = [], ignored = 0, visited = 0
        var companions = Set<String>()
        let rootParts = root.standardizedFileURL.pathComponents
        for case let file as URL in enumerator {
            visited += 1
            if visited > 200_000 { throw NSError(domain: "FolderScanner", code: 2, userInfo: [NSLocalizedDescriptionKey: "This folder is too large to scan at once. Add individual system folders instead."]) }
            let values = try file.resourceValues(forKeys: Set(keys))
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            if values.isDirectory == true && ["bios", "system", "support", "artwork", "covers", "images", "media", "saves"].contains(file.lastPathComponent.lowercased()) { enumerator.skipDescendants(); continue }
            guard values.isRegularFile == true else { continue }
            if file.lastPathComponent.lowercased() == "gamelist.xml" { lists.append(file); continue }
            let fileParts = file.standardizedFileURL.pathComponents
            guard fileParts.starts(with: rootParts) else { continue }
            let relative = fileParts.dropFirst(rootParts.count).joined(separator: "/")
            guard LibraryRules.safeRelativePath(relative) else { continue }
            var system = folder.detectSystems == true ? GameSystem.detect(rootName: root.lastPathComponent, relativePath: relative) : folder.system
            if file.pathExtension.lowercased() == "m3u" {
                let expected = folder.detectSystems == true ? GameSystem.namedFolder(rootName: root.lastPathComponent, relativePath: relative) : folder.system
                guard let playlist = try? DiskPlaylist(file: file, root: root, expected: expected) else { ignored += 1; continue }
                system = playlist.system
                for disk in playlist.disks {
                    companions.insert(disk.file.pathComponents.dropFirst(rootParts.count).joined(separator: "/"))
                }
            }
            #if canImport(ZIPFoundation)
            if folder.detectSystems == true, file.pathExtension.lowercased() == "zip" {
                if system == .gb, let handheld = ConsoleArchive.detect(file), handheld == .gba || handheld == .gbc {
                    system = handheld
                } else if system == .arcade, GameSystem.namedFolder(rootName: root.lastPathComponent, relativePath: relative) == nil {
                    let stem = file.deletingPathExtension().lastPathComponent.lowercased()
                    if catalogue.mame[stem] == nil, catalogue.fbneo[stem] == nil,
                       let console = ConsoleArchive.detect(file) { system = console }
                }
            }
            #endif
            guard let system, GameSystem.recognises(relative, for: system) else { ignored += 1; continue }
            if folder.detectSystems == true, system == .pcecd, file.pathExtension.lowercased() == "chd",
               GameSystem.namedFolder(rootName: root.lastPathComponent, relativePath: relative) == nil,
               catalogue.isArcadeDisc(file) { ignored += 1; continue }
            var game = Game(title: "", system: system, relativePath: relative, folderID: folder.id)
            if folder.detectSystems == true {
                game.hasMAMEDisc = catalogue.discSet(for: game)?.hasCompanion(beside: file)
                catalogue.routeAutomaticArcade(&game)
            }
            guard catalogue.isListed(game) else { ignored += 1; continue }
            games.append(catalogue.identify(game))
        }
        if let failure { throw failure }
        // Suppress individual disks only after the entire playlist validated.
        if !companions.isEmpty { games.removeAll { companions.contains($0.relativePath) } }
        var metadata: [String: GamelistEntry] = [:]
        for list in lists {
            for entry in GamelistReader.read(list, root: root) { metadata[entry.path] = entry }
        }
        for i in games.indices {
            guard let entry = metadata[games[i].relativePath] else { continue }
            if !entry.name.isEmpty { games[i].title = entry.name; games[i].catalogueTitle = entry.name }
            if !entry.summary.isEmpty { games[i].summary = String(entry.summary.prefix(2000)) }
            if !entry.maker.isEmpty { games[i].maker = entry.maker }
            if !entry.year.isEmpty { games[i].year = String(entry.year.prefix(4)) }
            games[i].localArtworkPath = entry.image
        }
        return FolderScanResult(games: games, ignored: ignored)
    }
    static func merge(_ scanned: [Game], into existing: inout [Game]) -> Int {
        // O(n), preserving save IDs, favourites and manually chosen titles/covers.
        func key(_ game: Game) -> String {
            // A mixed scan can now identify previously unlabelled console ZIPs.
            // The folder and path still identify the same saved game.
            let isLinkedZIP = game.folderID != nil && game.fileName.lowercased().hasSuffix(".zip")
            let family = isLinkedZIP ? "zip" : (game.system.isArcade ? "arcade" : game.system.rawValue)
            return "\(game.folderID?.uuidString ?? "")|\(family)|\(game.relativePath)"
        }
        var index = Dictionary(existing.enumerated().map { (key($0.element), $0.offset) }, uniquingKeysWith: { a, _ in a })
        var added = 0
        for var game in scanned {
            if let i = index[key(game)] {
                let old = existing[i]
                // An offline provider may briefly fail to read the central directory.
                if !old.system.isArcade && game.system.isArcade { continue }
                game.id = old.id; game.customTitle = old.customTitle; game.artwork = old.artwork
                game.preserveSaves(from: old)
                existing[i] = game
            } else { index[key(game)] = existing.count; existing.append(game); added += 1 }
        }
        return added
    }
}

struct GamelistEntry {
    var path = "", name = "", summary = "", maker = "", year = ""
    var image: String?
}

final class GamelistReader: NSObject, XMLParserDelegate {
    private var entries: [GamelistEntry] = []
    private var values: [String: String] = [:]
    private var tag = ""
    private var inside = false
    private let directory: URL
    private let root: URL
    init(directory: URL, root: URL) { self.directory = directory; self.root = root }
    static func read(_ file: URL, root: URL) -> [GamelistEntry] {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 10_000_000,
              let data = try? Data(contentsOf: file) else { return [] }
        let reader = GamelistReader(directory: file.deletingLastPathComponent(), root: root)
        let parser = XMLParser(data: data); parser.shouldResolveExternalEntities = false; parser.delegate = reader
        return parser.parse() ? reader.entries : []
    }
    private func relative(_ text: String) -> String? {
        guard !text.isEmpty, !text.hasPrefix("/"), !text.contains("://"), !text.contains("\\") else { return nil }
        let target = directory.appendingPathComponent(text).standardizedFileURL.resolvingSymlinksInPath()
        let base = root.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        guard target.pathComponents.starts(with: base) else { return nil }
        let path = target.pathComponents.dropFirst(base.count).joined(separator: "/")
        return LibraryRules.safeRelativePath(path) ? path : nil
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        tag = elementName
        if tag == "game" { inside = true; values = [:] }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inside { values[tag, default: ""] += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "game" {
            if let path = relative(values["path", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)) {
                entries.append(GamelistEntry(path: path, name: values["name", default: ""].trimmingCharacters(in: .whitespacesAndNewlines), summary: values["desc", default: ""], maker: values["publisher"] ?? values["developer"] ?? "", year: values["releasedate", default: ""], image: relative(values["image", default: ""].trimmingCharacters(in: .whitespacesAndNewlines))))
            }
            inside = false
        }
        tag = ""
    }
}
