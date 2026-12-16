import XCTest
@testable import SpamCore

final class FilesTests: XCTestCase {
    func testImportsValidRowsAndReportsTheOthers() {
        let csv = """
        \u{FEFF}numero;rotulo;acao
        11 98765-4321;"Banco; X";identificar

        0303 123 4567
        1130000000..1130000099;Central;bloquear
        123;Curto;bloquear
        11 98765-4322;Y;apagar
        """
        let result = CSVImporter.parse(csv)
        XCTAssertEqual(result.rows.map(\.line), [2, 4, 5])
        XCTAssertEqual(result.rows[0].rule.label, "Banco; X")
        XCTAssertEqual(result.rows[0].rule.action, .identify)
        XCTAssertEqual(result.rows[1].rule.label, "Spam")
        XCTAssertEqual(result.rows[1].rule.action, .block)
        XCTAssertEqual(result.rows[2].rule.numberCount, 100)
        XCTAssertEqual(result.issues.map(\.line), [6, 7])
    }

    func testImportHandlesCommaWindowsLinesAndEncoding() throws {
        // Built by hand: Foundation on Linux cannot encode to Windows-1252, only decode. 0xE7 is "ç".
        let data = Data("11987654321,Cobran".utf8) + Data([0xE7]) + Data("a,block\r\n11987654322,B,identify\r\n".utf8)
        let result = try CSVImporter.parse(data)
        XCTAssertEqual(result.rows.map(\.rule.label), ["Cobrança", "B"])
        XCTAssertTrue(result.issues.isEmpty)
    }

    func testWindows1252Fallback() {
        XCTAssertEqual(CSVImporter.decodeWindows1252(Data([0x43, 0xE7, 0x80, 0x93])), "Cç€“")
        XCTAssertNil(CSVImporter.decodeWindows1252(Data([0x41, 0x81])))
    }

    func testImportRejectsLargeFiles() {
        XCTAssertThrowsError(try CSVImporter.parse(Data(count: CSVImporter.maxBytes + 1))) {
            XCTAssertEqual($0 as? CSVImportError, .fileTooLarge)
        }
    }

    func testDirectoryFileRoundTrip() throws {
        let rows = CSVImporter.parse("1130000010..1130000012;A;bloquear\n1130000001;B;identificar\n1130000005;C").rows
        let data = DirectoryFile.encode(try RuleBook(rules: rows.map(\.rule)))
        var blocked: [Int64] = []
        try DirectoryFile.forEach(.block, in: data) { first, last, _ in blocked += Array(first...last) }
        XCTAssertEqual(blocked, [551_130_000_005, 551_130_000_010, 551_130_000_011, 551_130_000_012])
        var labels: [String] = []
        try DirectoryFile.forEach(.identify, in: data) { _, _, label in labels.append(label) }
        XCTAssertEqual(labels, ["B"])
    }

    func testDirectoryFileRejectsCorruption() {
        let cases: [(String, DirectoryFileError)] = [
            ("", .unsupportedVersion),
            ("OTHER\n", .unsupportedVersion),
            ("SPAMDIR1\nB\t5\n", .malformed(line: 2)),
            ("SPAMDIR1\nB\t9\t5\tx\n", .malformed(line: 2)),
            ("SPAMDIR1\nB\t5\t9\tx\nI\t9\t9\ty\n", .outOfOrder(line: 3)),
        ]
        for (text, expected) in cases {
            XCTAssertThrowsError(try DirectoryFile.forEach(.block, in: Data(text.utf8)) { _, _, _ in }, text) {
                XCTAssertEqual($0 as? DirectoryFileError, expected, text)
            }
        }
    }

    func testStorageRoundTripAndBackup() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = RuleStorage(folder: folder)
        XCTAssertEqual(try storage.load(), RuleBook())

        let book = try RuleBook(rules: CSVImporter.parse("11987654321;A").rows.map(\.rule))
        try storage.save(book)
        XCTAssertEqual(try storage.load(), book)

        try Data("broken".utf8).write(to: folder.appendingPathComponent("rules.json"))
        XCTAssertThrowsError(try storage.load())
        let backup = try storage.setAsideUnreadableRules()
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path))
        XCTAssertEqual(try storage.load(), RuleBook())
    }

    func testFindsGroupsRenamedBySideloading() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key><array><string>group.renamed</string></array>
        </dict></dict></plist>
        """
        let profile = Data([0x30, 0x82, 0xFF]) + Data(plist.utf8) + Data([0x00, 0xFF])
        XCTAssertEqual(
            AppGroup.candidates(info: [AppGroup.infoKey: "group.original"], profile: profile),
            ["group.original", "group.renamed"])
        XCTAssertEqual(AppGroup.candidates(info: [:], profile: Data("junk".utf8)), [])
    }
}
