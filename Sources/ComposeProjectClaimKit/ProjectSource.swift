/// Something that decides the project name or which compose files are read. Claims compare two of the same kind.
public enum ProjectSource: String, Sendable, Hashable, CaseIterable {
    /// `-p` / `--project-name`.
    case projectFlag
    /// `COMPOSE_PROJECT_NAME` exported in the shell.
    case shellVariable
    /// `COMPOSE_PROJECT_NAME` in the project's `.env`.
    case dotenvVariable
    /// `COMPOSE_PROJECT_NAME`, without saying where it is set.
    case variable
    /// The top-level `name:` of the compose file.
    case nameField
    /// The project directory's name.
    case directory
    /// `-f` / `--file`.
    case fileFlag
    /// `COMPOSE_FILE`.
    case composeFileVariable
    case composeYaml
    case composeYml
    case dockerComposeYml
    case dockerComposeYaml

    public enum Kind: Sendable, Hashable {
        /// Sources of the project name.
        case name
        /// Ways the compose files are chosen.
        case file
    }

    public var kind: Kind {
        switch self {
        case .projectFlag, .shellVariable, .dotenvVariable, .variable, .nameField, .directory: .name
        default: .file
        }
    }

    /// Where the source sits in the measured order, highest first; a range where the claim does not say enough.
    var rank: ClosedRange<Int> {
        switch self {
        case .projectFlag, .fileFlag: 0...0
        case .shellVariable, .composeFileVariable: 1...1
        case .dotenvVariable, .composeYaml: 2...2
        case .variable: 1...2
        case .nameField, .composeYml: 3...3
        case .directory, .dockerComposeYml: 4...4
        case .dockerComposeYaml: 5...5
        }
    }

    /// Whether this source wins over `other`; `nil` when they are different kinds, the same, or the claim does not
    /// say which `COMPOSE_PROJECT_NAME` it means and that decides it.
    public func beats(_ other: ProjectSource) -> Bool? {
        guard kind == other.kind, self != other else { return nil }
        if rank.upperBound < other.rank.lowerBound { return true }
        if rank.lowerBound > other.rank.upperBound { return false }
        return nil
    }

    /// Whether a value from this source that is not already a valid project name stops the command (`-p` and
    /// `COMPOSE_PROJECT_NAME`) instead of being normalised (`name:` and the folder name); `nil` for file sources.
    public var refusesInvalidNames: Bool? {
        switch self {
        case .projectFlag, .shellVariable, .dotenvVariable, .variable: true
        case .nameField, .directory: false
        default: nil
        }
    }

    /// The default file this source is, if any.
    public var fileName: String? {
        switch self {
        case .composeYaml: "compose.yaml"
        case .composeYml: "compose.yml"
        case .dockerComposeYml: "docker-compose.yml"
        case .dockerComposeYaml: "docker-compose.yaml"
        default: nil
        }
    }

    static func file(named name: String) -> ProjectSource? {
        allCases.first { $0.fileName == name }
    }
}
