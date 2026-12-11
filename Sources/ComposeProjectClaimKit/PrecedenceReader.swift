import Foundation

/// Reads "A overrides B" between two sources of the project name, or two ways of choosing compose files.
enum PrecedenceReader {
    struct Order: Hashable {
        let winner: ProjectSource
        let loser: ProjectSource
        let says: Bool
    }

    /// The source before the phrase wins.
    static let winnerFirst = ["overrides", "override", "overriding", "takes precedence over", "take precedence over",
                              "has precedence over", "have precedence over", "wins over", "win over", "beats", "beat",
                              "trumps", "trump", "outranks", "is preferred over", "are preferred over",
                              "preferred over", "takes priority over", "take priority over", "has priority over",
                              "have priority over", "higher priority than", "higher precedence than",
                              "comes before", "come before", "goes before", "is checked before", "checked before",
                              "is used instead of", "used instead of", "is used over", "used over", "wins against",
                              "supersedes", "supersede", "overrules", "overrule", "ahead of", "is picked over",
                              "picked over", "is chosen over", "chosen over", "replaces", "replace", "wins out over",
                              "is applied over", "falls back to", "fall back to", "falls back on",
                              "fall back on", "then", "followed by", "over", "rather than", "instead of",
                              "in preference to", "and not", "outranks", "outrank", "has the final say over",
                              "is consulted before"]
    /// The source after the phrase wins.
    static let loserFirst = ["is overridden by", "are overridden by", "overridden by", "gets overridden by",
                             "get overridden by", "loses to", "lose to", "lower priority than",
                             "lower precedence than", "is ignored in favour of", "is ignored in favor of",
                             "ignored in favour of", "ignored in favor of", "is replaced by", "replaced by",
                             "only applies if", "only applies when", "is only used if", "is only used when",
                             "only used if", "only used when", "is used only if", "is used only when", "only if",
                             "only when", "unless", "is ignored when", "is ignored if", "are ignored when",
                             "comes after", "come after", "is checked after", "checked after",
                             "gives way to", "give way to", "yields to", "yield to", "is superseded by",
                             "superseded by", "behind"]
    /// Words that say a source is missing: not a negation of the claim.
    static let absences = ["not set", "isn't set", "aren't set", "is unset", "are unset", "not given", "isn't given",
                           "not provided", "isn't provided", "not passed", "isn't passed", "not specified",
                           "isn't specified", "not defined", "isn't defined", "no -p", "no name:", "not present",
                           "isn't present", "is missing", "are missing", "is absent", "doesn't exist",
                           "does not exist", "is empty", "nothing else", "none of", "neither", "nor", "no other"]

    static func orders(_ scan: Scan, condition: String?, antecedent: ProjectSource? = nil,
                       lowestFirst: Bool = false, topic: Bool = false) -> [Order] {
        let named = SourceReader.mentions(scan, topic: topic)
        var mentions = named
        // "If you pass `-p`, Compose replaces the folder name": the condition's source opens the clause; so does
        // the previous clause's for a clause that starts "it ...".
        if let first = mentions.first, let pointed = conditionSource(condition, kind: first.source.kind)
            ?? pronoun(scan, antecedent, kind: first.source.kind),
           !mentions.contains(where: { $0.source == pointed }) {
            mentions.insert(SourceReader.Mention(source: pointed, position: scan.plain.startIndex), at: 0)
        }
        guard let verb = verb(scan, mentions: mentions) else {
            return ignored(scan, condition: condition, mentions: named)
                + fallback(scan, condition: condition, mentions: named)
        }
        let before = mentions.filter { $0.position < verb.position }
        let after = mentions.filter { $0.position > verb.position }
        var pairs: [(ProjectSource, ProjectSource)] = []
        if verb.chain {
            let listed = mentions.map(\.source)
            let chain = lowestFirst || Words.containsAny(scan.plain, ["lowest", "least"]) ? listed.reversed() : listed
            for (index, first) in chain.enumerated() {
                for second in chain.dropFirst(index + 1) where first.kind == second.kind {
                    pairs.append((first, second))
                }
            }
        } else if let near = before.last(where: { mention in
                      after.contains { $0.source.kind == mention.source.kind }
                  }),
                  let far = after.first(where: { $0.source.kind == near.source.kind }) {
            pairs.append(verb.winnerFirst ? (near.source, far.source) : (far.source, near.source))
        }
        guard !pairs.isEmpty, let says = polarity(scan, at: verb.position, words: verb.phrase) else { return [] }
        return pairs.filter { $0.0 != $0.1 }.map { Order(winner: $0.0, loser: $0.1, says: says) }
    }

    struct Verb {
        let position: String.Index
        let phrase: String
        let winnerFirst: Bool
        let chain: Bool
    }

    /// The precedence phrase that sits between two sources of the same kind.
    static func verb(_ scan: Scan, mentions: [SourceReader.Mention]) -> Verb? {
        guard let first = mentions.first, mentions.contains(where: { $0.source.kind == first.source.kind
            && $0.source != first.source }) || kinds(mentions) else { return nil }
        let candidates = (winnerFirst.map { ($0, true) } + loserFirst.map { ($0, false) }).compactMap { phrase, first in
            positions(of: phrase, in: scan).first { position in
                mentions.contains { $0.position < position } && mentions.contains { $0.position > position }
            }.map { Verb(position: $0, phrase: phrase, winnerFirst: first, chain: false) }
        }
        // An explicit verb decides; a list joined by "then" or ">" is read as an order only without one.
        let explicit = candidates.filter { !chainWords.contains($0.phrase) }
        let chained = mentions.count >= 3 && chainWords.contains { phrase in
            phrase.first?.isLetter == true ? Words.contains(scan.plain, phrase) : scan.plain.contains(phrase)
        }
        if explicit.isEmpty, chained, let position = mentions.dropFirst().first?.position {
            return Verb(position: position, phrase: "then", winnerFirst: true, chain: true)
        }
        // The longest phrase at the earliest place: "is overridden by" over "overrides".
        return (explicit.isEmpty ? candidates : explicit).min { lhs, rhs in
            lhs.position != rhs.position ? lhs.position < rhs.position : lhs.phrase.count > rhs.phrase.count
        }
    }

    static let chainWords = ["then", "followed by", ">", "\u{2192}", "->"]

    /// "`compose.yml`, since it comes before `compose.yaml`": the clause's "it" is the source the previous clause
    /// named.
    static func pronoun(_ scan: Scan, _ antecedent: ProjectSource?, kind: ProjectSource.Kind) -> ProjectSource? {
        guard let antecedent, antecedent.kind == kind,
              ["it ", "that ", "this ", "which ", "they "].contains(where: { scan.plain.hasPrefix($0) }) else {
            return nil
        }
        return antecedent
    }

    static func kinds(_ mentions: [SourceReader.Mention]) -> Bool {
        Set(mentions.map(\.source.kind)).count < mentions.count && Set(mentions.map(\.source)).count > 1
    }

    static func positions(of phrase: String, in scan: Scan) -> [String.Index] {
        var found: [String.Index] = []
        var start = scan.plain.startIndex
        let text = scan.plain
        while start < text.endIndex, let range = text.range(of: phrase, range: start..<text.endIndex) {
            if Words.bounded(text, range, phrase), !scan.inCode(range.lowerBound) { found.append(range.lowerBound) }
            start = scan.plain.index(after: range.lowerBound)
        }
        return found
    }

    /// "When you pass `-p`, `name:` is ignored": the condition's source wins over the clause's one.
    static func ignored(_ scan: Scan, condition: String?, mentions: [SourceReader.Mention]) -> [Order] {
        guard mentions.count == 1, let loser = mentions.first,
              let winner = conditionSource(condition, kind: loser.source.kind), winner != loser.source,
              let hit = scan.match(["is ignored", "are ignored", "gets ignored", "has no effect", "doesn't matter",
                                    "does not matter", "no longer matters", "is not used", "isn't used",
                                    "never used", "is skipped"]),
              !scan.hypothetical(before: hit.position) else { return [] }
        let rest = Sentences.negationCount(Self.withoutAbsences(scan.clause.prose))
            - Sentences.negationCount(hit.phrase)
        guard rest == 0 else { return [] }
        return [Order(winner: winner, loser: loser.source, says: true)]
    }

    /// "Without `name:`, Compose uses the folder name": the missing source wins over the one used in its place.
    static func fallback(_ scan: Scan, condition: String?, mentions: [SourceReader.Mention]) -> [Order] {
        guard mentions.count == 1, let used = mentions.first, let condition else { return [] }
        let missing = Set(SourceReader.mentions(Scan(Clause(condition))).map(\.source))
            .filter { $0.kind == used.source.kind && $0 != used.source }
        guard !missing.isEmpty,
              Words.containsAny(Sentences.plain(condition), absences + missingWords),
              let hit = scan.match(["uses", "use", "is used", "are used", "takes", "is taken", "kicks in", "applies",
                                    "decides", "comes from", "is what", "falls back", "defaults to", "default to",
                                    "picks", "names it after", "is named after", "goes by"]),
              !scan.hypothetical(before: hit.position),
              Sentences.negationCount(Self.withoutAbsences(scan.clause.prose)) == 0 else { return [] }
        return missing.sorted { $0.rawValue < $1.rawValue }.map { Order(winner: $0, loser: used.source, says: true) }
    }

    static let missingWords = ["without", "no", "if you don't", "missing", "if you do not", "absent", "unset"]

    static func conditionSource(_ condition: String?, kind: ProjectSource.Kind) -> ProjectSource? {
        guard let condition else { return nil }
        let sources = Set(SourceReader.mentions(Scan(Clause(condition))).map(\.source)).filter { $0.kind == kind }
        return sources.count == 1 ? sources.first : nil
    }

    /// `true` for "A overrides B", `false` for "A does not override B"; `nil` when another negation leaves it unsaid
    /// or the clause only supposes it.
    static func polarity(_ scan: Scan, at position: String.Index, words: String) -> Bool? {
        guard !scan.hypothetical(before: position) else { return nil }
        let count = Sentences.negationCount(withoutAbsences(scan.clause.prose))
        if count == 0 { return true }
        return count == 1 && scan.negated(before: position) ? false : nil
    }

    static func withoutAbsences(_ prose: String) -> String {
        let removed = absences.reduce(prose) { $0.replacingOccurrences(of: $1, with: " ") }
        // "no `-p`", "without `name:`": a missing source.
        return removed.replacingOccurrences(of: #"\b(no|without)\s+\u2022"#, with: " ", options: .regularExpression)
    }
}
