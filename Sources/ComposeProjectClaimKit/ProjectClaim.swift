/// One thing an answer says about how Compose finds and names a project.
public struct ProjectClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement: Compose does the thing (`says`) or does not.
        case statement(ProjectFact, says: Bool)
        /// `winner` wins over `loser` (`says`), or does not.
        case precedence(winner: ProjectSource, loser: ProjectSource, says: Bool)
        /// A value from `source` that is not a valid project name stops the command (`says`), or is normalised.
        case validation(ProjectSource, refuses: Bool)
        /// `value`, given through `source`, is refused (`refused`) or accepted.
        case refusal(value: String, source: ProjectSource, refused: Bool)
        /// Compose finds a file with this name without `-f` (`says`), or does not.
        case discovery(file: String, says: Bool)
        /// `COMPOSE_FILE` separates files with this character (`says`), or does not.
        case separator(Character, says: Bool)
        /// The project name the answer gives for the setup the conversation shows; `actual` is what Compose makes
        /// of it (`nil`: the command stops with "invalid project name").
        case projectName(stated: String, actual: String?)
        /// A container name the answer gives; `actual` is the name Compose gives (the same when it holds).
        case containerName(stated: String, actual: String)
        /// A `COMPOSE_FILE` value in the answer's own command or file that uses a separator Compose does not split on.
        case composeFileValue(String)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the code line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake.
    var repeatKey: String {
        switch kind {
        case let .statement(fact, says): "fact:\(fact.rawValue):\(says)"
        case let .precedence(winner, loser, says): "order:\(winner.rawValue):\(loser.rawValue):\(says)"
        case let .validation(source, refuses): "valid:\(source.rawValue):\(refuses)"
        case let .refusal(value, source, refused): "refusal:\(value):\(source.rawValue):\(refused)"
        case let .discovery(file, says): "found:\(file):\(says)"
        case let .separator(character, says): "separator:\(character):\(says)"
        case let .projectName(stated, _): "name:\(stated)"
        case let .containerName(stated, _): "container:\(stated)"
        case let .composeFileValue(value): "composefile:\(value)"
        }
    }
}

/// What one claim came to.
public struct ProjectFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: ProjectClaim
    public let severity: Severity
    /// What is so instead, for a wrong claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: ProjectClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's project claims came to.
public struct ProjectReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about how Compose finds or names a project that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// At least one claim is wrong.
        case wrong
    }

    public let findings: [ProjectFinding]
    public let verdict: Verdict

    public init(findings: [ProjectFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .wrong?: .wrong
        }
    }

    /// The wrong findings.
    public var flagged: [ProjectFinding] {
        findings.filter { $0.severity == .wrong }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding, each said once.
    public var corrections: [String] {
        var seen: Set<String> = []
        return flagged.compactMap(\.correction).filter { seen.insert($0).inserted }
    }

    public var summary: String {
        "\(verdict.rawValue): \(findings.count) claim(s), \(flagged.count) wrong"
    }
}
