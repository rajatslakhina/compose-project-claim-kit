/// Judges claims against what Compose 2.32.4 did.
struct ProjectEvaluator {
    func judge(_ claim: ProjectClaim) -> ProjectFinding? {
        let verdict: (holds: Bool, correction: String)?
        switch claim.kind {
        case let .statement(fact, says):
            verdict = (fact.truth == says, Wording.fact(fact))
        case let .precedence(winner, loser, says):
            verdict = winner.beats(loser).map { ($0 == says, Wording.precedence(winner: winner, loser: loser)) }
        case let .validation(source, refuses):
            verdict = source.refusesInvalidNames.map { ($0 == refuses, Wording.validation(source)) }
        case let .refusal(value, source, refused):
            let actual = source.refusesInvalidNames == true ? !ProjectNames.isValid(value)
                : ProjectNames.normalize(value) == nil
            verdict = (actual == refused, Wording.refusal(value, source: source, refused: actual))
        case let .discovery(file, says):
            verdict = (ProjectNames.defaultFiles.contains(file) == says, Wording.discovery(file))
        case let .separator(character, says):
            verdict = ((character == ":") == says, Wording.separator)
        case let .projectName(stated, actual):
            verdict = (stated == actual, Wording.projectName(actual))
        case let .containerName(stated, actual):
            verdict = (stated == actual, Wording.containerName(actual))
        case let .composeFileValue(value):
            verdict = (false, Wording.composeFileValue(value))
        }
        guard let verdict else { return nil }
        return ProjectFinding(claim: claim, severity: verdict.holds ? .holds : .wrong,
                              correction: verdict.holds ? nil : verdict.correction)
    }
}

/// Reads an answer's claims about how Docker Compose finds and names a project, and judges each against what
/// Compose did.
public struct ProjectClaimChecker: Sendable {
    public let reader: ProjectClaimReader

    public init() {
        reader = ProjectClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> ProjectScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [ProjectClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context))
    }

    public func judge(_ claim: ProjectClaim) -> ProjectFinding? {
        ProjectEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> ProjectReport {
        check(text, context: context, earlier: nil).report
    }

    func check(_ text: String, context: String,
               earlier: ProjectScene?) -> (report: ProjectReport, scene: ProjectScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene).compactMap(ProjectEvaluator().judge)
        return (ProjectReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: a later turn that is not about Compose projects itself keeps
/// only a mistake flagged earlier, stated again, and that repeat is marked.
public actor ProjectLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: ProjectClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: ProjectScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: ProjectClaimChecker = ProjectClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> ProjectReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        let kept = scene.ownMarker ? report.findings : report.findings.filter {
            $0.severity == .wrong && flaggedBefore.contains($0.claim.repeatKey)
        }
        let findings = kept.map { finding in
            var marked = finding
            if finding.severity == .wrong, flaggedBefore.contains(finding.claim.repeatKey) { marked.isRepeated = true }
            return marked
        }
        let marked = ProjectReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}
