import Foundation

public enum BackupExcludePolicy {
    public static let defaultMacOSExcludes: [String] = [
        "/.Spotlight-V100",
        "/.fseventsd",
        "/.TemporaryItems",
        "/.Trashes",
        "/.DocumentRevisions-V100",
        "/.MobileBackups",
        "/.MobileBackups.trash",
        "/.vol",
        "/Network",
        "/System/Volumes/Preboot",
        "/System/Volumes/Update",
        "/System/Volumes/VM",
        "/System/Volumes/Data/.Spotlight-V100",
        "/System/Volumes/Data/.fseventsd",
        "/System/Volumes/Data/.TemporaryItems",
        "/System/Volumes/Data/.Trashes",
        "/System/Volumes/Data/.DocumentRevisions-V100",
        "/private/var/db/DiagnosticMessages",
        "/private/var/db/uuidtext",
        "/private/var/folders/*/*/C",
        "/private/var/folders/*/*/T",
        "/private/var/tmp",
        "/tmp",
        "*/.DS_Store",
        "*/.Spotlight-V100",
        "*/.fseventsd",
        "*/.TemporaryItems",
        "*/.Trash",
        "*/Library/Application Support/CloudDocs",
        "*/Library/Application Support/FileProvider",
        "*/Library/Biome",
        "*/Library/Caches",
        "*/Library/Logs",
        "*/Library/Metadata/CoreSpotlight",
        "*/Library/Developer/CoreSimulator/Caches",
        "*/Library/Developer/Xcode/DerivedData",
        "*/Library/Containers/*/Data/Library/Caches",
        "*/Library/Group Containers/*/Library/Caches",
        "*/node_modules",
        "*/.build",
        "*/target",
        "*/.git/objects/pack/tmp_*"
    ]

    public static func excludes(for profile: BackupProfile, repository: BackupRepository) -> [String] {
        var patterns = profile.excludePatterns
        if case let .local(path) = repository.backend {
            guard let absolutePath = normalizedLocalRepositoryPath(path) else {
                return Array(Set(patterns)).sorted()
            }
            patterns.append(absolutePath)
            patterns.append(absolutePath == "/" ? "/**" : "\(absolutePath)/**")
        }
        return Array(Set(patterns)).sorted()
    }

    public static func literalPattern(for path: String) -> String {
        var result = ""
        for character in path {
            switch character {
            case "\\", "*", "?", "[":
                result.append("\\")
                result.append(character)
            default:
                result.append(character)
            }
        }
        return result
    }

    private static func normalizedLocalRepositoryPath(_ path: String) -> String? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let expandedPath = (trimmed as NSString).expandingTildeInPath
        guard expandedPath != "/" else {
            return "/"
        }

        let withoutTrailingSlashes = expandedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return expandedPath.hasPrefix("/") ? "/\(withoutTrailingSlashes)" : withoutTrailingSlashes
    }
}
