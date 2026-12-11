import Foundation

/// Reads what an answer says about how Compose finds and names a project.
public struct ProjectClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: ProjectScene) -> [ProjectClaim] {
        guard scene.aboutProjects, !scene.pinned else { return [] }
        var claims: [ProjectClaim] = []
        var lastProse = ""
        for block in AnswerBlocks.split(text) {
            if case .code = block.kind {
                if !Words.containsAny(Sentences.plain(lastProse), Self.warnings) {
                    claims += SeparatorReader.badValues(block.text).map {
                        ProjectClaim(kind: .composeFileValue($0), sentence: "COMPOSE_FILE=\($0)")
                    }
                }
                continue
            }
            lastProse = block.lines.last { !$0.trimmed.isEmpty } ?? ""
            let lines = Self.readable(block.lines)
            claims += ListReader.orders(lines).map { ProjectClaim(kind: $0, sentence: lines.joined(separator: " ")) }
            for sentence in Sentences.split(lines) where !sentence.hasSuffix("?") {
                if scene.foreign, !Words.containsAny(Sentences.plain(sentence), ["compose", "docker"]) { continue }
                claims += self.claims(sentence: sentence, scene: scene)
            }
        }
        var unique: [ProjectClaim] = []
        for claim in claims where !unique.contains(where: { $0.kind == claim.kind }) { unique.append(claim) }
        return unique
    }

    static let warnings = ["don't", "do not", "wrong", "broken", "instead of", "avoid", "won't work", "will not work",
                           "fails", "incorrect", "not like this", "breaks", "mistake", "never"]

    func claims(sentence: String, scene: ProjectScene) -> [ProjectClaim] {
        let text = Self.normalized(Self.unquoted(sentence))
        var kinds: [ProjectClaim.Kind] = []
        if !Words.containsAny(Sentences.plain(text), Self.warnings) {
            kinds += SeparatorReader.badValues(text).map { .composeFileValue($0) }
        }
        // Precedence reads the sentence as written: "X rather than Y" is one claim, not a claim and a denial.
        var antecedent: ProjectSource?
        let lowestFirst = Words.containsAny(Sentences.plain(sentence), ["lowest", "least important"])
        let topic = Words.containsAny(Sentences.plain(sentence), ["project", "project name", "compose_project_name"])
        for (raw, condition) in Self.clauses(Self.unquoted(sentence)) {
            let scan = Scan(Clause(raw, condition: condition))
            let orders = PrecedenceReader.orders(scan, condition: condition, antecedent: antecedent,
                                                 lowestFirst: lowestFirst, topic: topic)
            if !scan.clause.isInstruction {
                kinds += orders.map { .precedence(winner: $0.winner, loser: $0.loser, says: $0.says) }
            }
            let sources = Set(SourceReader.mentions(scan).map(\.source))
            antecedent = sources.count == 1 ? sources.first : nil
        }
        for (raw, condition) in Self.clauses(text) {
            let scan = Scan(Clause(raw, condition: condition))
            kinds += names(scan, condition: condition, scene: scene)
            // A goal ("To keep the name, pass `-p`") or an instruction states nothing about Compose.
            guard !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to ") else { continue }
            kinds += FactReader.statements(scan, condition: condition).compactMap { statement in
                Self.silenced(statement.fact, scene) ? nil : .statement(statement.fact, says: statement.says)
            }
            kinds += ValidationReader.validations(scan, condition: condition).map { .validation($0.0, refuses: $0.1) }
            kinds += ValidationReader.refusals(scan).map {
                .refusal(value: $0.value, source: $0.source, refused: $0.refused)
            }
            kinds += DiscoveryReader.discoveries(scan).map { .discovery(file: $0.0, says: $0.1) }
            kinds += DiscoveryReader.choices(scan, asked: scene.defaultFilesAsked).map {
                .precedence(winner: $0.0, loser: $0.1, says: true)
            }
            kinds += SeparatorReader.separators(scan).map { .separator($0.0, says: $0.1) }
        }
        return kinds.map { ProjectClaim(kind: $0, sentence: sentence) }
    }

    /// Facts about `.env` are not judged where the turn finds the file in a parent directory (a `.env` in the
    /// current directory is read first there) or uses `--env-file` (which replaces `.env`).
    static func silenced(_ fact: ProjectFact, _ scene: ProjectScene) -> Bool {
        switch fact {
        case .dotenvFromProjectDirectory: scene.parentDiscovery || scene.envFileFlag
        case .dotenvSetsProjectName, .composeFileInDotenv: scene.envFileFlag
        case .nameFromWorkingDirectory: !(scene.parentDiscovery || scene.fileElsewhere)
        default: false
        }
    }

    func names(_ scan: Scan, condition: String?, scene: ProjectScene) -> [ProjectClaim.Kind] {
        var kinds: [ProjectClaim.Kind] = []
        if !scene.knownNames.isEmpty {
            for stated in NameReader.projectNames(scan, condition: condition) {
                let actual: String? = scene.knownNames.contains(.name(stated)) ? stated : Self.actual(scene)
                kinds.append(.projectName(stated: stated, actual: actual))
            }
        }
        if !scene.fixedContainerNames, condition.map({ !NameReader.mentionsSetup($0) }) ?? true {
            for stated in NameReader.containerNames(scan) {
                guard let actual = NameReader.actualContainer(stated, scene: scene) else { continue }
                kinds.append(.containerName(stated: stated, actual: actual ?? stated))
            }
        }
        return kinds
    }

    /// The name the setup gives after the answer's changes, else before them; `nil` when Compose refuses it.
    static func actual(_ scene: ProjectScene) -> String? {
        if case let .name(name)? = [scene.after, scene.before].first(where: { $0 != .unknown }) { return name }
        return nil
    }

    /// Negations that describe the setup, not the claim.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"), (", not ", "; not "),
                           (" rather than ", "; not "), (" instead of ", "; not "), ("no matter", "regardless of"),
                           (" while ", ", while ")]

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            return rewrites.reduce(piece.text) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    /// The sentence's clauses, each with the leading condition it carries.
    static func clauses(_ text: String) -> [(String, String?)] {
        Sentences.clauses(text).map(splitCondition)
    }

    static func listContinues(_ rest: String) -> Bool {
        guard rest.hasPrefix("`"), let close = rest.dropFirst().firstIndex(of: "`") else { return false }
        let after = rest[rest.index(after: close)...]
        return after.hasPrefix(",") || after.hasPrefix(" or ") || after.hasPrefix(" and ")
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ",
                                  "with ", "without ", "for ", "after ", "since "]

    /// "If `-p` isn't given, the folder name is used": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            // "Without `name:`, `-p` or `COMPOSE_PROJECT_NAME` ...": a comma inside a list of code is not the end.
            if Self.listContinues(rest) { continue }
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }
}

/// Reads an ordered list of sources ("1. `-p` 2. `COMPOSE_PROJECT_NAME` 3. `name:`") under a line about order.
enum ListReader {
    static let orderWords = ["order", "precedence", "priority", "highest first", "first match wins",
                             "checked in this order"]

    static func orders(_ lines: [String]) -> [ProjectClaim.Kind] {
        var found: [ProjectClaim.Kind] = []
        var run: [ProjectSource] = []
        var ordered = false
        func close() {
            if ordered, run.count >= 2 {
                for (index, first) in run.enumerated() {
                    for second in run.dropFirst(index + 1) where first.kind == second.kind && first != second {
                        found.append(.precedence(winner: first, loser: second, says: true))
                    }
                }
            }
            run = []
        }
        for line in lines {
            let sources = Set(SourceReader.mentions(Scan(Clause(line))).map(\.source))
            if sources.count == 1, let source = sources.first, line.count < 160 {
                run.append(source)
            } else {
                close()
                ordered = Words.containsAny(Sentences.plain(line), orderWords)
            }
        }
        close()
        return found
    }
}
