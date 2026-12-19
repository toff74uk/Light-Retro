import XCTest
import ZIPFoundation
@testable import LightRetro

final class ComputerArchiveTests: XCTestCase {
    func testLooseSingleGameZIPsAndPlaylists() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("Loose.zip")
        let archive = try Archive(url: file, accessMode: .create)
        func add(_ name: String) throws {
            try archive.addEntry(with: name, type: .file, uncompressedSize: Int64(1), provider: { _, _ in Data([1]) })
        }
        try add("README.md")
        try add("__MACOSX/._disk.adf")
        try add("Adventure/Disk.ADF")
        XCTAssertEqual(ConsoleArchive.detect(file), .amiga)
        let folder = GameFolder(name: "ROMs", system: .arcade, bookmark: Data(), detectSystems: true)
        let scanned = try FolderScanner.scan(folder: folder, root: root)
        XCTAssertEqual(scanned.games.map(\.system), [.amiga])
        let extracted = try ConsoleArchive.extract(file, system: .amiga, destination: root.appendingPathComponent("out"))
        XCTAssertEqual(try Data(contentsOf: extracted), Data([1]))
        try add("Second.adf")
        XCTAssertNil(ConsoleArchive.detect(file))
        XCTAssertThrowsError(try ConsoleArchive.extract(file, system: .amiga, destination: root.appendingPathComponent("ambiguous")))

        let list = root.appendingPathComponent("Archive.zip")
        let other = try Archive(url: list, accessMode: .create)
        try other.addEntry(with: "Unsafe.m3u", type: .file, uncompressedSize: Int64(1), provider: { _, _ in Data([1]) })
        XCTAssertNil(ConsoleArchive.detect(list))
        XCTAssertThrowsError(try ConsoleArchive.extract(list, system: .c64, destination: root.appendingPathComponent("playlist")))
    }
}
