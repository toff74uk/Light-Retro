import Foundation

enum GameSystem: String, Codable, CaseIterable, Identifiable {
    case arcade, fbneo, nes, n64, snes, mega, pce, pcecd, scumm
    case amiga, c64, bbc, gb, gbc, gba, sms, gg, sg
    var id: String { rawValue }
    var title: String {
        switch self {
        case .arcade: return "MAME / Arcade"
        case .fbneo: return "FinalBurn Neo"
        case .nes: return "NES"
        case .n64: return "Nintendo 64"
        case .snes: return "Super Nintendo"
        case .mega: return "Mega Drive"
        case .pce: return "PC Engine"
        case .pcecd: return "PC Engine CD"
        case .scumm: return "SCUMM Adventures"
        case .amiga: return "Amiga"
        case .c64: return "Commodore 64"
        case .bbc: return "BBC Micro"
        case .gb: return "Game Boy"
        case .gbc: return "Game Boy Colour"
        case .gba: return "Game Boy Advance"
        case .sms: return "Master System"
        case .gg: return "Game Gear"
        case .sg: return "SG-1000"
        }
    }
    var core: String? {
        switch self {
        case .arcade: return "mamearcade"
        case .n64: return "mupen64plus_next"
        case .nes: return "fceumm"
        case .snes: return "snes9x"
        case .mega, .sms, .gg, .sg: return "genesis_plus_gx"
        case .amiga: return "puae"
        case .c64: return "vice_x64"
        case .bbc: return "b2"
        case .gb, .gbc, .gba: return "mgba"
        case .pce, .pcecd: return "mednafen_pce_fast"
        case .fbneo: return "fbneo"
        case .scumm: return nil
        }
    }
    var isComputer: Bool { self == .amiga || self == .c64 || self == .bbc }
    var diskExtensions: Set<String> {
        switch self {
        case .amiga: return ["adf", "adz", "dms", "fdi"]
        case .c64: return ["d64", "d71", "d81", "g64", "x64"]
        case .bbc: return ["ssd", "dsd"]
        default: return []
        }
    }
    var extensions: Set<String> {
        switch self {
        case .arcade, .fbneo: return ["zip", "7z"]
        case .nes: return ["nes", "unf", "unif", "zip"]
        case .n64: return ["n64", "v64", "z64", "zip"]
        case .snes: return ["sfc", "smc", "fig", "zip"]
        case .mega: return ["md", "gen", "smd", "bin", "zip"]
        case .pce: return ["pce", "bin", "zip"]
        case .pcecd: return ["cue", "chd", "ccd"]
        case .scumm: return ["scummvm"]
        case .amiga: return diskExtensions.union(["lha", "m3u", "zip"])
        case .c64: return diskExtensions.union(["prg", "p00", "t64", "tap", "crt", "m3u", "zip"])
        case .bbc: return diskExtensions.union(["zip"])
        case .gb: return ["gb", "sgb", "zip"]
        case .gbc: return ["gbc", "zip"]
        case .gba: return ["gba", "zip"]
        case .sms: return ["sms", "zip"]
        case .gg: return ["gg", "zip"]
        case .sg: return ["sg", "zip"]
        }
    }
    var help: String {
        switch self {
        case .arcade: return "Use MAME 0.289 sets. Link the complete arcade folder so parent and BIOS ZIPs stay together; keep each CHD in its matching game subfolder. Start the game ZIP, not the CHD."
        case .n64: return "Use .z64, .n64 or .v64 ROMs, or a ZIP containing one ROM. Left stick moves, right stick controls C buttons, left trigger is Z. Runs without JIT; demanding games may be slow."
        case .scumm: return "SCUMM engine and pointer controls are planned for a later build."
        case .fbneo: return "Only arcade set names on Light Retro Android’s FBNeo list appear here. Keep the original archive names and place parent sets and BIOS ZIPs beside the games."
        case .pcecd: return "Link a folder containing your disc and all its tracks. Import your syscard3.pce BIOS in Settings."
        case .amiga: return "Use ADF, ADZ, DMS or FDI floppies, or WHDLoad LHA games. For multiple disks, link the folder with a plain M3U playlist. Add your kick34005.A500 or kick40068.A1200 in Settings for better compatibility."
        case .c64: return "Add your C64 firmware in Settings. Use D64, D71, D81, G64 or X64 disks, PRG, P00, T64, TAP or CRT files. For multiple disks, link the folder with a plain M3U playlist. Try the other joystick port if a game ignores input."
        case .bbc: return "Experimental. Add your BBC firmware in Settings, then choose an auto-booting SSD or DSD image. Disk changes are kept for this player. Save states are unavailable."
        case .gb: return "Use GB or SGB files, or a ZIP containing one game."
        case .gbc: return "Use GBC files, or a ZIP containing one game."
        case .gba: return "Use GBA files, or a ZIP containing one game."
        case .sms: return "Use SMS files, or a ZIP containing one game."
        case .gg: return "Use GG files, or a ZIP containing one game."
        case .sg: return "Use SG files, or a ZIP containing one game."
        default: return "Add ROMs or ZIPs containing one game. Folder contents stay in place; a zipped console game is temporarily unpacked when played."
        }
    }
    static func recognises(_ name: String, for system: GameSystem) -> Bool {
        let components = name.replacingOccurrences(of: "\\", with: "/").split(separator: "/")
        guard !components.contains(where: { ["bios", "system", "support", "artwork", "covers"].contains($0.lowercased()) }),
              let file = components.last?.lowercased(),
              !["syscard3.pce", "bios_e.sms", "bios_u.sms", "bios_j.sms", "bios.gg", "bios_md.bin",
                "bios_cd_e.bin", "bios_cd_j.bin", "bios_cd_u.bin", "gb_bios.bin", "gbc_bios.bin",
                "gba_bios.bin", "sgb_bios.bin", "basic-901226-01.bin", "kernal-901227-03.bin",
                "chargen-901225-01.bin", "dos1541ii-251968-03.bin"].contains(file) else { return false }
        let stem = ((name as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
        if system == .arcade || system == .fbneo, ["neogeo", "pgm", "cps3", "qsound", "naomi", "awbios", "stvbios", "skns", "cchip", "decocass", "aristmk5"].contains(stem) { return false }
        return system.extensions.contains((name as NSString).pathExtension.lowercased())
    }
    var isArcade: Bool { self == .arcade || self == .fbneo }
    static let playable = allCases.filter { $0.core != nil }
    var aliases: Set<String> {
        switch self {
        case .arcade: return ["mame", "arcade", "arcades"]
        case .fbneo: return ["fbneo", "finalburnneo", "fbn"]
        case .nes: return ["nes", "nintendo", "famicom", "nintendoentertainmentsystem"]
        case .n64: return ["n64", "nintendo64"]
        case .snes: return ["snes", "supernintendo", "superfamicom", "sfc"]
        case .mega: return ["mega", "megadrive", "genesis", "segagenesis", "segamegadrivegenesis"]
        case .pce: return ["pce", "pcengine", "turbografx", "turbografx16", "tg16"]
        case .pcecd: return ["pcecd", "pcenginecd", "turbografxcd", "tgcd", "tg16cd"]
        case .scumm: return ["scumm", "scummvm"]
        case .amiga: return ["amiga", "commodoreamiga", "amiga500", "amiga1200", "a500", "a1200", "amigaaga", "amigaocs"]
        case .c64: return ["c64", "c64games", "commodore64", "cbm64", "vice", "vice64"]
        case .bbc: return ["bbc", "bbcmicro", "bbcmicrocomputer", "acornbbcmicro", "bbcb", "bbcmaster"]
        case .gb: return ["gb", "sgb", "gameboy", "supergameboy", "nintendogameboy"]
        case .gbc: return ["gbc", "gameboycolor", "gameboycolour", "nintendogameboycolor", "nintendogameboycolour"]
        case .gba: return ["gba", "gameboyadvance", "nintendogameboyadvance"]
        case .sms: return ["sms", "mastersystem", "segamastersystem", "segamastersystemmarkiii", "markiii"]
        case .gg: return ["gg", "gamegear", "segagamegear"]
        case .sg: return ["sg", "sg1000", "segasg1000"]
        }
    }
    private static let foldersByName = Dictionary(uniqueKeysWithValues:
        playable.flatMap { system in system.aliases.map { ($0, system) } }
    )
    static func namedFolder(rootName: String, relativePath: String) -> GameSystem? {
        let parts = relativePath.split(separator: "/").dropLast().map(String.init)
        for name in ([rootName] + parts).reversed() {
            let key = name.lowercased().filter { $0.isLetter || $0.isNumber }
            if let system = foldersByName[key] { return system }
        }
        return nil
    }
    static func detect(rootName: String, relativePath: String) -> GameSystem? {
        if let named = namedFolder(rootName: rootName, relativePath: relativePath) {
            if recognises(relativePath, for: named) { return named }
            // Many libraries keep all three generations together in "Game Boy".
            if named == .gb {
                return [GameSystem.gbc, .gba].first { recognises(relativePath, for: $0) }
            }
            return nil
        }
        let ext = (relativePath as NSString).pathExtension.lowercased()
        let system: GameSystem?
        switch ext {
        case "nes", "unf", "unif": system = .nes
        case "n64", "v64", "z64": system = .n64
        case "sfc", "smc", "fig": system = .snes
        case "md", "gen", "smd": system = .mega
        case "pce": system = .pce
        case "cue", "ccd", "chd": system = .pcecd
        case "adf", "adz", "dms", "fdi": system = .amiga
        case "d64", "d71", "d81", "g64", "x64", "t64", "p00", "prg": system = .c64
        // TAP, CRT and LHA are shared with unrelated formats. Require a system folder.
        case "ssd", "dsd": system = .bbc
        case "gb", "sgb": system = .gb
        case "gbc": system = .gbc
        case "gba": system = .gba
        case "sms": system = .sms
        case "gg": system = .gg
        case "sg": system = .sg
        case "zip", "7z": system = .arcade
        default: system = nil
        }
        return system.flatMap { recognises(relativePath, for: $0) ? $0 : nil }
    }
}

struct Game: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var system: GameSystem
    var relativePath: String
    var folderID: UUID?
    var artwork: String?
    var catalogueTitle: String?
    var year: String?
    var maker: String?
    var summary: String?
    var customTitle: String?
    var localArtworkPath: String?
    // Older automatic-folder entries may already have save states from another core.
    var originalSaveSystem: GameSystem?
    var hasMAMEDisc: Bool?
    var isArcadeDiscCompanion: Bool?
    mutating func preserveSaves(from previous: Game) {
        originalSaveSystem = previous.originalSaveSystem ?? (previous.system == system ? nil : previous.system)
    }
    var alternateSaveFolder: String? {
        guard let originalSaveSystem, originalSaveSystem != system else { return nil }
        return system.rawValue
    }
    var fileName: String { (relativePath as NSString).lastPathComponent }
    var romStem: String { (fileName as NSString).deletingPathExtension }
    var displayTitle: String { customTitle ?? title }
    var collectionFolder: String { folderID == nil ? "Imported files" : ((relativePath as NSString).deletingLastPathComponent.isEmpty ? "Root folder" : (relativePath as NSString).deletingLastPathComponent) }
}

struct GameFolder: Identifiable, Codable {
    var id = UUID()
    var name: String
    var system: GameSystem
    var bookmark: Data
    var detectSystems: Bool?
    var subtitle: String { detectSystems == true ? "All systems · automatic detection" : system.title }
}

enum ControlResponse: String, CaseIterable, Codable {
    case steady = "Steady", standard = "Standard", quick = "Quick"

    var deadZone: Float {
        switch self { case .steady: return 0.24; case .standard: return 0.12; case .quick: return 0.06 }
    }
    var digitalThreshold: Float {
        switch self { case .steady: return 0.65; case .standard: return 0.5; case .quick: return 0.33 }
    }
    func stick(x: Float, y: Float) -> (Float, Float) {
        let length = hypot(x, y)
        guard length > deadZone else { return (0, 0) }
        let magnitude = (min(1, length) - deadZone) / (1 - deadZone)
        let gain: Float
        switch self { case .steady: gain = magnitude * magnitude; case .standard: gain = magnitude; case .quick: gain = sqrt(magnitude) }
        return (x * gain / length, y * gain / length)
    }
    func touchDirections(x: Float, y: Float) -> Set<Int> {
        guard hypot(x, y) > deadZone else { return [] }
        var directions = Set<Int>()
        if abs(x) >= abs(y) * 0.5 { directions.insert(x < 0 ? 6 : 7) }
        if abs(y) >= abs(x) * 0.5 { directions.insert(y < 0 ? 4 : 5) }
        return directions
    }
}

enum TouchJoypadType: String, CaseIterable, Codable {
    case joystick = "Joystick"
    case continuous = "Continuous finger movement"
    case dpad = "D-pad"
}

// Tracks movement between samples, not displacement from the initial touch.
// A small accumulated distance filters stationary-finger jitter. Direction
// stays held until the next intentional movement, or until contact ends.
struct FingerMovement {
    private var previous: (Float, Float)?
    private(set) var direction: (Float, Float) = (0, 0)
    mutating func move(x: Float, y: Float) -> (Float, Float) {
        guard x.isFinite && y.isFinite else { reset(); return direction }
        guard let previous else { self.previous = (x, y); return direction }
        let dx = x - previous.0, dy = y - previous.1
        let distance = hypot(dx, dy)
        if distance >= 2 {
            direction = (dx / distance, dy / distance)
            self.previous = (x, y)
        }
        return direction
    }
    mutating func reset() { previous = nil; direction = (0, 0) }
}

struct PlayerProfile: Identifiable, Codable {
    var id = UUID()
    var name: String
    var favourites: Set<UUID> = []
    var recent: [UUID: Date] = [:]
    var theme = "orange"
    var leftHanded = false
    // Optional additions preserve all libraries saved by 0.1/0.2.
    var compactTiles: Bool?
    var colourHex: String?
    var colourStrength: Double?
    var brightness: Double?
    var darkText: Bool?
    var hiddenSystems: Set<GameSystem>?
    var systemOrder: [String]?
    // Optional profile preference: nil preserves the original two-column layout.
    var showCategoryColumn: Bool?
    var screensaverMinutes: Int?
    var controlResponse: ControlResponse?
    var largeTouchButtons: Bool?
    var touchJoypadType: TouchJoypadType?
    var arcadeTouchButtons: [String: Int]?
    var actionsOnLeft: Bool?
    var raisedPad: Bool?

    var orderedSystems: [GameSystem] {
        let playable = GameSystem.playable
        guard let systemOrder else { return playable }
        var remaining = Set(playable)
        let saved = systemOrder.compactMap(GameSystem.init(rawValue:)).filter { remaining.remove($0) != nil }
        return saved + playable.filter { remaining.contains($0) }
    }

    mutating func moveSystem(_ system: GameSystem, offset: Int) {
        var systems = orderedSystems
        guard let index = systems.firstIndex(of: system),
              systems.indices.contains(index + offset) else { return }
        systems.swapAt(index, index + offset)
        systemOrder = systems.map(\.rawValue)
    }

    func touchButtonOverride(for game: Game) -> Int? {
        guard game.system.isArcade, let count = arcadeTouchButtons?[game.romStem.lowercased()],
              (2...6).contains(count) else { return nil }
        return count
    }
    mutating func setTouchButtonOverride(_ count: Int?, for game: Game) {
        guard game.system.isArcade else { return }
        let key = game.romStem.lowercased()
        if let count, (2...6).contains(count) {
            if arcadeTouchButtons == nil { arcadeTouchButtons = [:] }
            arcadeTouchButtons?[key] = count
        } else {
            arcadeTouchButtons?.removeValue(forKey: key)
        }
    }
}

struct LibraryData: Codable {
    var version = 1
    var games: [Game] = []
    var folders: [GameFolder] = []
    var profiles = [PlayerProfile(name: "Player 1")]
    var currentProfile: UUID?
    var downloadArtwork: Bool?
}

struct LibraryPage {
    static let size = 200
    let count: Int
    let index: Int
    let games: ArraySlice<Game>

    init(_ results: [Game], index requestedIndex: Int) {
        count = max(1, (results.count + Self.size - 1) / Self.size)
        index = min(max(0, requestedIndex), count - 1)
        games = results.dropFirst(index * Self.size).prefix(Self.size)
    }
}

enum LibraryRules {
    static func safeRelativePath(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.contains("\\") &&
        !path.split(separator: "/").contains("..") && !path.contains("\0")
    }
    static func displayName(_ filename: String) -> String {
        let stem = ((filename as NSString).lastPathComponent as NSString).deletingPathExtension
        return cleanTitle(stem)
    }
    static func cleanTitle(_ title: String) -> String {
        // Catalogue titles are *not* file paths. Preserve "/" characters in titles and dates.
        let clean = title.replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: #"\s*\((?:USA|US|Europe|Japan|World|U|E|J|Rev|En|Proto|Beta)\b[^)]*\)"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s*\[[^\]]*\]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? title : clean
    }
    static func upsert(_ candidate: Game, in games: inout [Game]) {
        if games.contains(where: { $0.folderID == candidate.folderID && $0.relativePath == candidate.relativePath && $0.system == candidate.system }) { return }
        games.append(candidate)
    }
}
