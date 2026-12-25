import Foundation

/// The localisations of one app that are not in the set the user keeps.
public struct AppLanguageFiles: Equatable {
    public let appURL: URL
    public let folders: [URL]
    public let bytes: Int64
}

public enum LanguageRemovalError: LocalizedError, Equatable {
    case signatureAlreadyInvalid
    case wouldBreakSignature

    public var errorDescription: String? {
        switch self {
        case .signatureAlreadyInvalid:
            return "Skipped: its code signature cannot be verified."
        case .wouldBreakSignature:
            return "Skipped: removing languages breaks its signature, so they were put back."
        }
    }
}

/// Finds and removes unwanted `.lproj` folders from installed apps.
///
/// Only an app's own `Contents/Resources` is considered. Frameworks and nested helper apps
/// carry signatures of their own, and removing files from them can stop the app launching.
public struct LanguageFileScanner {
    private let applicationDirectories: [URL]
    private let sizer: DirectorySizer
    private let verifySignature: (URL) -> Bool
    private let fileManager = FileManager.default

    public init(
        applicationDirectories: [URL] = LanguageFileScanner.defaultDirectories,
        sizer: DirectorySizer = DirectorySizer(),
        verifySignature: @escaping (URL) -> Bool = LanguageFileScanner.hasValidSignature
    ) {
        self.applicationDirectories = applicationDirectories
        self.sizer = sizer
        self.verifySignature = verifySignature
    }

    public static var defaultDirectories: [URL] {
        [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications")
        ]
    }

    // MARK: - Language names

    /// Reduces a folder or locale name (`en-GB`, `pt_BR`, `English`) to its language code.
    /// Regional variants are kept or removed together with their language.
    public static func languageCode(for name: String) -> String {
        let legacy = [
            "english": "en", "french": "fr", "german": "de", "italian": "it",
            "japanese": "ja", "spanish": "es", "dutch": "nl"
        ]
        let base = name.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? name
        return legacy[base.lowercased()] ?? base.lowercased()
    }

    /// The system's preferred languages, plus English.
    public static func defaultKeptLanguages(preferred: [String] = Locale.preferredLanguages) -> Set<String> {
        Set(preferred.map(languageCode(for:))).union(["en"])
    }

    // MARK: - Scanning

    /// Every language any scanned app ships, for the user to choose from.
    public func availableLanguages() -> Set<String> {
        Set(applications().flatMap { localisations(of: $0).map { Self.languageCode(for: name(of: $0)) } })
            .subtracting(["base"])
    }

    public func scan(keeping kept: Set<String>) -> [AppLanguageFiles] {
        applications()
            .compactMap { files(in: $0, keeping: kept) }
            .sorted { $0.bytes > $1.bytes }
    }

    public func files(in app: URL, keeping kept: Set<String>) -> AppLanguageFiles? {
        guard !kept.isEmpty, isEligible(app) else { return nil }

        var keep = kept
        keep.insert("base")
        // The app falls back to its development language, so that one always stays.
        if let region = info(of: app)?["CFBundleDevelopmentRegion"] as? String {
            keep.insert(Self.languageCode(for: region))
        }

        let all = localisations(of: app)
        let unwanted = all.filter { !keep.contains(Self.languageCode(for: name(of: $0))) }

        // An app that ships none of the kept languages would be left with no text at all.
        let keepsSomething = all.contains { keep.contains(Self.languageCode(for: name(of: $0))) }
        guard keepsSomething, !unwanted.isEmpty else { return nil }

        let bytes = unwanted.reduce(Int64(0)) { $0 + sizer.allocatedSize(of: $1).bytes }
        guard bytes > 0 else { return nil }
        return AppLanguageFiles(appURL: app, folders: unwanted, bytes: bytes)
    }

    // MARK: - Removal

    /// Removes an app's unwanted localisations, and puts them back if that invalidates its
    /// code signature.
    public func remove(_ files: AppLanguageFiles, useTrash: Bool) throws {
        guard verifySignature(files.appURL) else { throw LanguageRemovalError.signatureAlreadyInvalid }

        // Permanent deletion still goes through a staging folder, so it can be undone
        // until the signature has been checked.
        let staging = fileManager.temporaryDirectory.appendingPathComponent("lproj-\(UUID().uuidString)")
        if !useTrash {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        }

        var moved: [(original: URL, current: URL)] = []
        do {
            for folder in files.folders {
                if useTrash {
                    var resulting: NSURL?
                    try fileManager.trashItem(at: folder, resultingItemURL: &resulting)
                    if let current = resulting as URL? {
                        moved.append((folder, current))
                    }
                } else {
                    let current = staging.appendingPathComponent(folder.lastPathComponent)
                    try fileManager.moveItem(at: folder, to: current)
                    moved.append((folder, current))
                }
            }
            guard verifySignature(files.appURL) else { throw LanguageRemovalError.wouldBreakSignature }
        } catch {
            // If putting one back fails, the staging folder is left in place on purpose.
            for item in moved {
                try fileManager.moveItem(at: item.current, to: item.original)
            }
            try? fileManager.removeItem(at: staging)
            throw error
        }

        try? fileManager.removeItem(at: staging)
    }

    public static func hasValidSignature(_ app: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", "--strict", app.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    // MARK: - Helpers

    private func applications() -> [URL] {
        applicationDirectories.flatMap { directory in
            (try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ))?.filter { $0.pathExtension == "app" } ?? []
        }
    }

    /// Apple's apps are protected by the system, this app must not edit itself, and an app
    /// owned by another user (App Store installs) cannot be changed without root.
    private func isEligible(_ app: URL) -> Bool {
        guard let identifier = info(of: app)?["CFBundleIdentifier"] as? String,
              !identifier.hasPrefix("com.apple."),
              identifier != "com.tomerglick.MacStorageCleanup" else {
            return false
        }
        // EPERM is macOS App Management protecting another developer's app, which the user
        // can grant. Those stay listed so that running the job can say what to allow.
        return access(resources(of: app).path, W_OK) == 0 || errno == EPERM
    }

    private func info(of app: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
    }

    private func resources(of app: URL) -> URL {
        app.appendingPathComponent("Contents/Resources")
    }

    private func localisations(of app: URL) -> [URL] {
        (try? fileManager.contentsOfDirectory(at: resources(of: app), includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "lproj" } ?? []
    }

    private func name(of folder: URL) -> String {
        folder.deletingPathExtension().lastPathComponent
    }
}
