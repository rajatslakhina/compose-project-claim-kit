import Foundation

/// Reads which facts a clause states and whether it says Compose does each one.
enum FactReader {
    struct Statement: Hashable {
        let fact: ProjectFact
        let says: Bool
    }

    static func statements(_ scan: Scan, condition: String?) -> [Statement] {
        let around = Sentences.plain(condition ?? "")
        return FactCue.all.compactMap { cue -> Statement? in
            guard about(cue.subjects, scan, around),
                  cue.alsoNeeds.allSatisfy({ about($0, scan, around) }),
                  scan.match(cue.elsewhere, code: true) == nil else { return nil }
            return says(cue, scan).map { Statement(fact: cue.fact, says: $0) }
        }
    }

    /// One of the phrases occurs in the clause (code counts) or in its leading condition. A phrase that starts with
    /// a symbol (`${`, `-f`, `.env`) counts anywhere, inside a longer code span too.
    static func about(_ phrases: [String], _ scan: Scan, _ around: String) -> Bool {
        scan.match(phrases, code: true) != nil || Words.containsAny(around, phrases)
            || phrases.contains { phrase in
                phrase.first.map { !$0.isLetter && !$0.isNumber } == true
                    && (scan.plain.contains(phrase) || around.contains(phrase))
            }
    }

    /// Where the clause names the subject: a polarity word inside it is part of the name.
    static func subjectRanges(_ cue: FactCue, _ scan: Scan) -> [Range<String.Index>] {
        (cue.subjects + cue.alsoNeeds.flatMap(\.self)).flatMap { phrase in
            var ranges: [Range<String.Index>] = []
            var start = scan.plain.startIndex
            while start < scan.plain.endIndex,
                  let range = scan.plain.range(of: phrase, range: start..<scan.plain.endIndex) {
                ranges.append(range)
                start = scan.plain.index(after: range.lowerBound)
            }
            return ranges
        }
    }

    static func says(_ cue: FactCue, _ scan: Scan) -> Bool? {
        let settledDoes = scan.match(cue.settledDoes, code: true) != nil
        let settledKeeps = scan.match(cue.settledKeeps, code: true) != nil
        if settledDoes != settledKeeps { return settledDoes }
        if settledDoes { return nil }
        let names = subjectRanges(cue, scan)
        func found(_ phrases: [String]) -> (position: String.Index, phrase: String)? {
            phrases.compactMap { phrase -> (String.Index, String)? in
                guard let position = scan.position(of: phrase, code: phrase.first == "-" || phrase.first == "$"),
                      !names.contains(where: { $0.contains(position) && $0.lowerBound != position }) else {
                    return nil
                }
                return (position, phrase)
            }.min { $0.0 < $1.0 }
        }
        let does = found(cue.does)
        let keeps = found(cue.keeps)
        guard (does == nil) != (keeps == nil), let hit = does ?? keeps else { return nil }
        // A negation inside the subject's own words ("with no `name:`") says nothing about Compose.
        let named = (cue.subjects + cue.alsoNeeds.flatMap(\.self)).filter { scan.position(of: $0, code: true) != nil }
        let ignoring = named.map(Sentences.negationCount).max() ?? 0
        guard !scan.hypothetical(before: hit.position),
              let turned = scan.turned(at: hit.position, words: hit.phrase, ignoring: ignoring) else { return nil }
        return (does != nil) != turned
    }
}
