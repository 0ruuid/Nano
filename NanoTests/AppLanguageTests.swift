import XCTest
@testable import Nano

final class AppLanguageTests: XCTestCase {
    private let bundleID = "com.nanoapp.Nano.AppLanguageTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: bundleID)
        defaults.removePersistentDomain(forName: bundleID)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: bundleID)
        super.tearDown()
    }

    func testNoOwnSettingFollowsTheSystem() {
        XCTAssertEqual(AppLanguage.current(defaults: defaults, bundleID: bundleID), .system)
    }

    func testStoredChoiceRoundTrips() {
        AppLanguage.turkish.store(in: defaults)
        XCTAssertEqual(AppLanguage.current(defaults: defaults, bundleID: bundleID), .turkish)
        AppLanguage.english.store(in: defaults)
        XCTAssertEqual(AppLanguage.current(defaults: defaults, bundleID: bundleID), .english)
        AppLanguage.simplifiedChinese.store(in: defaults)
        XCTAssertEqual(defaults.stringArray(forKey: AppLanguage.defaultsKey), ["zh-Hans"])
        XCTAssertEqual(AppLanguage.current(defaults: defaults, bundleID: bundleID), .simplifiedChinese)
        AppLanguage.system.store(in: defaults)
        XCTAssertEqual(AppLanguage.current(defaults: defaults, bundleID: bundleID), .system)
    }

    func testSimplifiedChineseMatchesScriptAndRegion() {
        for code in ["zh", "zh-Hans", "zh-CN", "zh_SG", "zh-Hans-HK"] {
            XCTAssertEqual(AppLanguage.choice(for: code), .simplifiedChinese, code)
        }
        for code in ["zh-Hant", "zh-TW", "zh-HK", "zh-Hant-CN"] {
            XCTAssertEqual(AppLanguage.choice(for: code), .system, code)
        }
        XCTAssertEqual(
            Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: ["zh-CN"]).first,
            "zh-Hans"
        )
    }

    func testSimplifiedChineseStringsAreBundled() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "zh-Hans", withExtension: "lproj"))
        let bundle = try XCTUnwrap(Bundle(url: url))
        XCTAssertEqual(bundle.localizedString(forKey: "Interface language", value: nil, table: nil), "界面语言")
        XCTAssertEqual(bundle.localizedString(forKey: "interface-language.system", value: nil, table: nil), "跟随系统")
        XCTAssertEqual(
            bundle.localizedString(forKey: "NSCameraUsageDescription", value: nil, table: "InfoPlist"),
            "Nano 会显示私密的相机实时预览，不会录制。"
        )
    }

    func testRegionalCodesMapToTheirLanguage() {
        XCTAssertEqual(AppLanguage.choice(for: "tr-TR"), .turkish)
        XCTAssertEqual(AppLanguage.choice(for: "en-GB"), .english)
        XCTAssertEqual(AppLanguage.choice(for: "de"), .system)
        XCTAssertEqual(AppLanguage.choice(for: "system"), .system)
    }
}
