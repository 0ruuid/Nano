import AppKit
import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case turkish = "tr"
    case simplifiedChinese = "zh-Hans"

    static let defaultsKey = "AppleLanguages"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "interface-language.system", defaultValue: "System")
        case .english: "English"
        case .turkish: "Türkçe"
        case .simplifiedChinese: "简体中文"
        }
    }

    /// The choice stored in Nano's own defaults domain. A global
    /// `AppleLanguages` is the macOS language, so it reads as `.system`.
    static func current(
        defaults: UserDefaults = .standard,
        bundleID: String? = Bundle.main.bundleIdentifier
    ) -> AppLanguage {
        guard let bundleID,
              let languages = defaults.persistentDomain(forName: bundleID)?[defaultsKey] as? [String],
              let first = languages.first
        else { return .system }
        return choice(for: first)
    }

    static func choice(for code: String) -> AppLanguage {
        // The locale supplies the likely script for region-only codes such as zh-CN and zh-TW.
        let language = Locale.Language(identifier: code)
        switch language.languageCode?.identifier {
        case "en": return .english
        case "tr": return .turkish
        case "zh" where language.script?.identifier == "Hans": return .simplifiedChinese
        default: return .system
        }
    }

    static var running: AppLanguage {
        choice(for: Bundle.main.preferredLocalizations.first ?? "en")
    }

    func store(in defaults: UserDefaults = .standard) {
        switch self {
        case .system: defaults.removeObject(forKey: Self.defaultsKey)
        default: defaults.set([rawValue], forKey: Self.defaultsKey)
        }
    }

    /// Opens a fresh copy of Nano once this one has quit, then quits. Bundle
    /// strings are fixed at launch, so a relaunch is how macOS apps switch.
    @MainActor
    static func relaunch() {
        let path = Bundle.main.bundlePath
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "i=0; while kill -0 \"$1\" 2>/dev/null; do i=$((i+1)); [ $i -gt 50 ] && exit 0; sleep 0.2; done; /usr/bin/open \"$2\"", "sh",
                             String(ProcessInfo.processInfo.processIdentifier), path]
        do {
            try process.run()
        } catch {
            return
        }
        NSApp.terminate(nil)
    }
}
