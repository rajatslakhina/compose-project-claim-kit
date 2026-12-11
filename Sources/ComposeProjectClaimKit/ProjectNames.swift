/// How Compose turns a name into a project name, measured on Compose 2.32.4 (`Scripts/oracle/project.json`).
public enum ProjectNames {
    static let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_-")

    /// What Compose makes of a folder name or a `name:` value: lowercased, every character other than `a-z`, `0-9`,
    /// `_` and `-` dropped, then leading `_` and `-` dropped. `nil` when nothing is left.
    public static func normalize(_ name: String) -> String? {
        let kept = name.lowercased().filter { allowed.contains($0) }
        let trimmed = String(kept.drop { $0 == "_" || $0 == "-" })
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Whether `-p` or `COMPOSE_PROJECT_NAME` (shell or `.env`) takes the value as it is. Those sources are not
    /// normalised: anything else stops the command with "invalid project name".
    public static func isValid(_ name: String) -> Bool {
        guard let first = name.first, first.isASCII, first.isLetter || first.isNumber else { return false }
        return name.allSatisfy { allowed.contains($0) }
    }

    /// The default compose file names, in the order Compose prefers them when several sit in one folder.
    public static let defaultFiles = ["compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml"]
}
