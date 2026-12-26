import XCTest
@testable import MacStorageCleanupCore

final class LanguageFileScannerTests: XCTestCase {
    private var root: URL!
    private var app: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("lang-\(UUID().uuidString)")
        app = try makeApp(identifier: "com.example.app", languages: ["Base", "English", "fr", "de", "pt_BR"])
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeApp(identifier: String, languages: [String], name: String = "Example") throws -> URL {
        let app = root.appendingPathComponent("\(name).app")
        for language in languages {
            let folder = app.appendingPathComponent("Contents/Resources/\(language).lproj")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 4096).write(to: folder.appendingPathComponent("Localizable.strings"))
        }
        let info = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        return app
    }

    private func scanner(verify: @escaping (URL) -> Bool = { _ in true }) -> LanguageFileScanner {
        LanguageFileScanner(applicationDirectories: [root], verifySignature: verify)
    }

    private func remaining() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: app.appendingPathComponent("Contents/Resources").path))
    }

    func testLanguageCodeFoldsRegionsAndLegacyNames() {
        XCTAssertEqual(LanguageFileScanner.languageCode(for: "en-GB"), "en")
        XCTAssertEqual(LanguageFileScanner.languageCode(for: "pt_BR"), "pt")
        XCTAssertEqual(LanguageFileScanner.languageCode(for: "English"), "en")
        XCTAssertEqual(LanguageFileScanner.defaultKeptLanguages(preferred: ["he-IL"]), ["he", "en"])
    }

    func testRemovesOnlyUnkeptLanguages() throws {
        let found = try XCTUnwrap(scanner().scan(keeping: ["en", "pt"]).first)
        try scanner().remove(found, useTrash: false)
        XCTAssertEqual(try remaining(), ["Base.lproj", "English.lproj", "pt_BR.lproj"])
    }

    func testRestoresWhenSignatureBreaks() throws {
        let found = try XCTUnwrap(scanner().scan(keeping: ["en"]).first)
        var calls = 0
        let breaking = scanner { _ in calls += 1; return calls == 1 }
        XCTAssertThrowsError(try breaking.remove(found, useTrash: false))
        XCTAssertEqual(try remaining().count, 5)
    }

    func testLeavesAlreadyInvalidAppAlone() throws {
        let found = try XCTUnwrap(scanner().scan(keeping: ["en"]).first)
        XCTAssertThrowsError(try scanner { _ in false }.remove(found, useTrash: false))
        XCTAssertEqual(try remaining().count, 5)
    }

    func testSkipsAppleAppsAndAppsWithNoKeptLanguage() throws {
        try FileManager.default.removeItem(at: app)
        _ = try makeApp(identifier: "com.apple.thing", languages: ["en", "fr"], name: "Apple")
        _ = try makeApp(identifier: "com.example.french", languages: ["fr", "de"], name: "French")
        XCTAssertTrue(scanner().scan(keeping: ["he"]).isEmpty)
    }
}
