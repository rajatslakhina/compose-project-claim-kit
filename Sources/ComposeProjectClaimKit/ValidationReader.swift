import Foundation

/// Reads what a clause says happens to a name that is not already a valid project name: refused, or normalised.
enum ValidationReader {
    static let badNames = ["uppercase", "upper-case", "upper case", "capital", "capitals", "capital letters",
                           "capitalized", "capitalised", "mixed case", "mixed-case", "camelcase", "camel case",
                           "dots", "dot", "periods", "period", "spaces", "space", "special characters",
                           "invalid characters", "illegal characters", "other characters", "non-alphanumeric",
                           "punctuation", "accented", "unicode", "leading underscore", "leading hyphen",
                           "leading dash", "starts with an underscore", "starts with a hyphen", "starts with a dash",
                           "disallowed characters", "unsupported characters", "odd characters", "weird characters",
                           "caps", "lowercase", "lower-case", "lower case", "lowercases", "lowercased",
                           "converted to lowercase", "downcases", "downcased", "made lowercase", "forced to lowercase"]
    static let refuse = ["error", "errors", "errors out", "fails", "fail", "failing", "rejected", "rejects", "reject",
                         "refused", "refuses", "refuse", "invalid project name", "not allowed", "won't accept",
                         "will not accept", "must be lowercase", "has to be lowercase", "needs to be lowercase",
                         "must be all lowercase", "stops", "aborts", "complains", "invalid", "isn't accepted",
                         "is not accepted", "doesn't accept", "does not accept", "bails", "exits", "blows up"]
    static let normalise = ["lowercased", "lowercases", "lowercase it", "converted to lowercase", "converts",
                            "converted", "normalised", "normalized", "normalises", "normalizes", "sanitised",
                            "sanitized", "sanitizes", "sanitises", "stripped", "strips", "dropped", "drops",
                            "removed", "removes", "turned into", "folded", "cleaned", "cleans", "silently",
                            "fixes it up", "fixed up", "made lowercase", "forced to lowercase", "downcased",
                            "downcases", "mangled", "rewritten", "rewrites", "becomes", "become"]

    static func validations(_ scan: Scan, condition: String?) -> [(ProjectSource, Bool)] {
        let sources = Set(SourceReader.mentions(scan).map(\.source).filter { $0.kind == .name })
            .union(conditionSources(condition))
        guard !sources.isEmpty, aboutBadName(scan, condition) else { return [] }
        let refused = scan.match(refuse)
        let normalised = scan.match(normalise)
        // "must be lowercase" (a rule) and "is lowercased" (a repair) together say nothing clear.
        guard (refused == nil) != (normalised == nil), let hit = refused ?? normalised,
              !scan.hypothetical(before: hit.position) else { return [] }
        let ignoring = badNames.filter { scan.position(of: $0) != nil }.map(Sentences.negationCount).max() ?? 0
        guard let turned = scan.turned(at: hit.position, words: hit.phrase, ignoring: ignoring) else { return [] }
        let refuses = (refused != nil) != turned
        return sources.sorted { $0.rawValue < $1.rawValue }.map { ($0, refuses) }
    }

    /// "`-p 2024q4` is refused": a value shown with `-p`, `COMPOSE_PROJECT_NAME`, `name:` or a folder, and whether
    /// the clause says it is refused or accepted.
    struct Refusal {
        let value: String
        let source: ProjectSource
        let refused: Bool
    }

    static let accept = ["accepted", "accepts", "works", "is fine", "is valid", "valid", "allowed", "goes through",
                         "is ok"]
    static let variableName = #"^[A-Z_][A-Z0-9_]*$"#

    static func refusals(_ scan: Scan) -> [Refusal] {
        let sources = Set(SourceReader.mentions(scan).map(\.source).filter { $0.kind == .name })
        guard sources.count == 1, let source = sources.first else { return [] }
        let refused = scan.match(refuse)
        let accepted = scan.match(accept)
        guard (refused == nil) != (accepted == nil), let hit = refused ?? accepted,
              !scan.hypothetical(before: hit.position),
              let turned = scan.turned(at: hit.position, words: hit.phrase) else { return [] }
        let says = (refused != nil) != turned
        return scan.codes.compactMap { code, range -> Refusal? in
            let value = lastWord(code)
            guard range.lowerBound < hit.position, NameReader.candidate(value), !value.contains(" "),
                  value.rangeOfCharacter(from: .letters) != nil || value.allSatisfy(\.isNumber),
                  value.range(of: variableName, options: .regularExpression) == nil else { return nil }
            return Refusal(value: value, source: source, refused: says)
        }
    }

    /// The value in `-p Shop`, or the whole span.
    static func lastWord(_ code: String) -> String {
        guard let space = code.lastIndex(of: " ") else { return code }
        return String(code[code.index(after: space)...])
    }

    static func conditionSources(_ condition: String?) -> Set<ProjectSource> {
        guard let condition else { return [] }
        return Set(SourceReader.mentions(Scan(Clause(condition))).map(\.source).filter { $0.kind == .name })
    }

    /// The clause speaks of a name that is not valid as it stands: in words, or as a code span (`MyApp`, `my.app`).
    static func aboutBadName(_ scan: Scan, _ condition: String?) -> Bool {
        let codes = scan.codes.map(\.code) + Sentences.codeSpans(condition ?? "")
        return scan.match(badNames) != nil || Words.containsAny(Sentences.plain(condition ?? ""), badNames)
            || codes.contains { code in
                let value = lastWord(code)
                return !value.isEmpty && !ProjectNames.isValid(value)
                    && value.range(of: variableName, options: .regularExpression) == nil
                    && !value.hasPrefix("-") && !value.contains("/")
                    && !value.contains("=") && !value.hasSuffix(":") && !value.contains("$")
                    && !value.lowercased().hasSuffix(".yml") && !value.lowercased().hasSuffix(".yaml")
                    && value != ".env" && value.rangeOfCharacter(from: .letters) != nil
            }
    }
}

/// Reads which file names a clause says Compose finds without `-f`.
enum DiscoveryReader {
    static let finds = ["picks up", "pick up", "picked up", "finds", "find", "found", "detects", "detect", "detected",
                        "looks for", "look for", "recognizes", "recognises", "recognized", "recognised",
                        "default name", "default names", "by default", "automatically", "auto-detected",
                        "autodetected", "discovers", "discovered", "searches for", "loads", "loaded", "reads",
                        "supported names", "supported name", "valid names", "is used", "are used"]

    static func discoveries(_ scan: Scan) -> [(String, Bool)] {
        guard scan.match(["-f", "--file", "compose_file", "override", "include", "extends", "-f -", "rename",
                          "renamed", "renaming", "points", "point", "change", "changes", "changed", "edit", "edits",
                          "edited", "next to", "dockerfile", "restart", "recreate", "context", "inside", "in the file"],
                         code: true) == nil,
              let hit = scan.match(finds) else { return [] }
        let defaults = ProjectNames.defaultFiles.filter { !FileNames.positions(of: $0, in: scan.plain).isEmpty }
        let others = FileNames.others(in: scan.codes.map(\.code))
        guard !defaults.isEmpty || !others.isEmpty, !scan.hypothetical(before: hit.position),
              let turned = scan.turned(at: hit.position, words: hit.phrase) else { return [] }
        var found = (defaults + others).map { ($0.lowercased(), !turned) }
        // "Compose only looks for `docker-compose.yml`": the other default names are said not to be found.
        if !turned, others.isEmpty, defaults.count == 1, Words.containsAny(scan.plain, ["only", "just", "solely"]),
           let missing = ProjectNames.defaultFiles.first(where: { !defaults.contains($0) }) {
            found.append((missing, false))
        }
        return found
    }
}

extension DiscoveryReader {
    static let picks = ["picks", "pick", "picked", "uses", "use", "used", "chooses", "chose", "chosen", "reads",
                        "loads", "goes with", "takes", "wins", "is used", "gets used", "is picked", "is chosen",
                        "is the one", "it'll use", "it will use"]

    /// "It picks `docker-compose.yaml`" when the question names two default files: that file wins over the others.
    static func choices(_ scan: Scan, asked: [String]) -> [(ProjectSource, ProjectSource)] {
        let named = ProjectNames.defaultFiles.filter { !FileNames.positions(of: $0, in: scan.plain).isEmpty }
        guard asked.count >= 2, named.count == 1, let chosen = named.first, asked.contains(chosen),
              let winner = ProjectSource.file(named: chosen), let hit = scan.match(picks),
              !scan.hypothetical(before: hit.position), scan.turned(at: hit.position, words: hit.phrase) == false,
              scan.match(["if", "were", "would", "-f", "--file", "compose_file"], code: true) == nil else { return [] }
        return asked.filter { $0 != chosen }.compactMap { ProjectSource.file(named: $0).map { (winner, $0) } }
    }
}

/// Reads which character a clause says separates the files in `COMPOSE_FILE`.
enum SeparatorReader {
    static let names: [(Character, [String])] = [
        (":", ["colon", "colons", "colon-separated", "colon separated", "colon-delimited"]),
        (",", ["comma", "commas", "comma-separated", "comma separated", "comma-delimited"]),
        (";", ["semicolon", "semicolons", "semicolon-separated", "semicolon separated", "semi-colon",
               "semi-colons", "semicolon-delimited"])
    ]

    static func separators(_ scan: Scan) -> [(Character, Bool)] {
        guard Words.contains(scan.plain, "compose_file"), !Words.contains(scan.plain, "compose_path_separator"),
              scan.match(["separat", "separator", "separated", "delimit", "delimited", "delimiter", "split", "joined",
                          "join", "list", "between"]) != nil || scan.match(["separat"], code: false) != nil
                || scan.plain.contains("separat") || scan.plain.contains("delimit") else { return [] }
        return names.compactMap { character, words -> (Character, Bool)? in
            guard let hit = scan.match(words), !scan.hypothetical(before: hit.position),
                  let turned = scan.turned(at: hit.position, words: hit.phrase) else { return nil }
            return (character, !turned)
        }
    }

    /// A `COMPOSE_FILE=a.yml,b.yml` value in the answer's own code: a separator Compose does not split on.
    static func badValues(_ text: String) -> [String] {
        guard !text.contains("COMPOSE_PATH_SEPARATOR") else { return [] }
        let pattern = #"COMPOSE_FILE=["']?([^\s"'`]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match -> String? in
            guard let found = Range(match.range(at: 1), in: text) else { return nil }
            let value = String(text[found])
            let parts = value.split(whereSeparator: { $0 == "," || $0 == ";" })
            let yamlParts = parts.filter { $0.hasSuffix(".yml") || $0.hasSuffix(".yaml") }
            return parts.count > 1 && yamlParts.count == parts.count && !value.contains(":") ? value : nil
        }
    }
}
