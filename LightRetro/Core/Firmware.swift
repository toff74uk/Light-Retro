import Foundation

struct Firmware: Identifiable {
    let system: GameSystem
    let title: String
    let name: String
    let bytes: Int
    let required: Bool
    var id: String { name }

    init(_ system: GameSystem, _ title: String, _ name: String, _ bytes: Int, required: Bool = true) {
        self.system = system
        self.title = title
        self.name = name
        self.bytes = bytes
        self.required = required
    }

    static let files = [
        Firmware(.bbc, "Operating system 1.2", "os12.rom", 16384),
        Firmware(.bbc, "BASIC II", "basic2.rom", 16384),
        Firmware(.bbc, "1770 DFS", "dfs1770.rom", 16384),
        Firmware(.c64, "BASIC", "basic-901226-01.bin", 8192),
        Firmware(.c64, "Kernal", "kernal-901227-03.bin", 8192),
        Firmware(.c64, "Character set", "chargen-901225-01.bin", 4096),
        Firmware(.c64, "1541-II drive", "dos1541ii-251968-03.bin", 16384),
        Firmware(.amiga, "A500 Kickstart 1.3", "kick34005.A500", 262144, required: false),
        Firmware(.amiga, "A1200 Kickstart 3.1", "kick40068.A1200", 524288, required: false),
        Firmware(.pcecd, "Super CD-ROM²", "syscard3.pce", 262144, required: false)
    ]

    enum Status { case missing, wrongSize, present }
    func status(in directory: URL) -> Status {
        let file = directory.appendingPathComponent(name)
        guard let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true else { return .missing }
        return values.fileSize == bytes ? .present : .wrongSize
    }

    static func problem(for system: GameSystem, in directory: URL) -> String? {
        let missing = files.filter { $0.system == system && $0.required && $0.status(in: directory) != .present }
        guard !missing.isEmpty else { return nil }
        let names = missing.map { "\($0.name)  ·  \($0.bytes / 1024) KB" }.joined(separator: "\n")
        return "Before playing on \(system.title), import these files in Settings → BIOS & resources. Check the filenames and sizes.\n\n" + names
    }
}
