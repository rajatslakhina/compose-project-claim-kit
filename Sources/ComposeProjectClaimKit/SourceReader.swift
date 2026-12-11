import Foundation

/// Finds where a clause names a source of the project name or of the compose files.
enum SourceReader {
    struct Mention: Hashable {
        let source: ProjectSource
        let position: String.Index
    }

    static let flag = ["-p", "--project-name", "project-name flag"]
    static let fileFlag = ["-f", "--file"]
    static let variable = "compose_project_name"
    static let nameField = ["name:", "top-level name", "top level name", "the name field", "name field", "name key",
                            "name property", "name attribute", "name: key", "name: field", "name: line",
                            "name: entry", "name: value", "name entry"]
    static let directory = ["folder name", "directory name", "name of the folder", "name of the directory",
                            "folder's name", "directory's name", "basename", "the folder", "the directory",
                            "project directory", "project folder", "its folder", "its directory", "containing folder",
                            "containing directory", "current folder", "current directory", "working directory",
                            "dir name", "dirname", "folder it", "directory it", "directory you", "folder you"]
    static let shell = ["shell", "exported", "export", "environment variable", "env var", "env variable",
                        "your environment", "the environment", "terminal", "inline"]
    static let dotenv = [".env"]
    /// Words that make `-p` or `-f` something else: a port, `mkdir -p`, `rm -f`, `tail -f`.
    static let otherFlags = ["docker run", "mkdir", "ssh", "port", "ports", "rm -f", "tail -f", "logs -f", "cp -p",
                             "docker rm", "grep", "kill"]

    /// `topic`: the sentence is about the project name, so "the shell" and "`.env`" alone name its sources.
    static func mentions(_ scan: Scan, topic: Bool = false) -> [Mention] {
        var found: [Mention] = []
        let other = scan.match(otherFlags, code: true) != nil
            || scan.codes.contains { $0.code.range(of: #"\d+:\d+"#, options: .regularExpression) != nil }
        if !other {
            found += all(flag, in: scan).map { Mention(source: .projectFlag, position: $0) }
            found += all(fileFlag, in: scan).map { Mention(source: .fileFlag, position: $0) }
        }
        found += all(["compose_file"], in: scan).map { Mention(source: .composeFileVariable, position: $0) }
        found += all(nameField, in: scan).map { Mention(source: .nameField, position: $0) }
        found += all(directory, in: scan).map { Mention(source: .directory, position: $0) }
        found += variables(scan, topic: topic)
        for name in ProjectNames.defaultFiles {
            if let file = ProjectSource.file(named: name) {
                found += FileNames.positions(of: name, in: scan.plain).map { Mention(source: file, position: $0) }
            }
        }
        // One place per position, and one mention for overlapping phrases of a source ("the folder name").
        var unique: [Mention] = []
        for mention in found.sorted(by: { $0.position < $1.position }) where !unique.contains(where: {
            $0.position == mention.position || $0.source == mention.source
                && scan.plain.distance(from: $0.position, to: mention.position) < 12
        }) {
            unique.append(mention)
        }
        return unique
    }

    /// `COMPOSE_PROJECT_NAME`, placed in the shell or `.env` by the words right after it (or before it); and, in a
    /// clause that names the variable, "the shell" or "`.env`" on their own.
    static func variables(_ scan: Scan, topic: Bool) -> [Mention] {
        let hits = all([variable], in: scan)
        var found: [Mention] = []
        for (index, hit) in hits.enumerated() {
            let end = index + 1 < hits.count ? hits[index + 1] : scan.plain.endIndex
            let after = String(scan.plain[hit..<end].prefix(48))
            // The words before reach back no further than the previous mention.
            let start = index > 0 ? scan.plain.index(hits[index - 1], offsetBy: variable.count) : scan.plain.startIndex
            let before = String(scan.plain[start..<hit].suffix(10))
            found.append(Mention(source: place(after, before), position: hit))
        }
        guard !hits.isEmpty || topic || Words.contains(scan.plain, "project name") else { return found }
        let named = Set(found.map(\.source))
        if !named.contains(.dotenvVariable) {
            found += dotenvAlone(scan).map { Mention(source: .dotenvVariable, position: $0) }
        }
        if !named.contains(.shellVariable),
           !hits.isEmpty || scan.match(["shell variable", "exported", "the shell", "exported variable"]) != nil {
            found += all(["the shell", "shell variable", "exported variable", "an export", "shell export",
                          "exported"], in: scan).map { Mention(source: .shellVariable, position: $0) }
        }
        return found
    }

    static func place(_ after: String, _ before: String) -> ProjectSource {
        let dotenv = Words.containsAny(after, ["in .env", "in the .env", "in your .env", "from .env", "from the .env",
                                               "in a .env", "via .env", "in .env file", "inside .env"])
            || before.hasSuffix(".env's ") || Words.containsAny(before, [".env file's", "the .env"])
        let shell = Words.containsAny(after, ["in the shell", "in your shell", "exported", "from the shell",
                                              "in the environment", "from the environment", "as an environment",
                                              "env var", "environment variable"])
            || Words.containsAny(before, ["export", "exported", "shell", "shell's"])
        if dotenv != shell { return dotenv ? .dotenvVariable : .shellVariable }
        return .variable
    }

    /// `.env` as a place, not `--env-file` or `.env.local`.
    static func dotenvAlone(_ scan: Scan) -> [String.Index] {
        var found: [String.Index] = []
        var start = scan.plain.startIndex
        let text = scan.plain
        while start < text.endIndex, let range = text.range(of: ".env", range: start..<text.endIndex) {
            let before = range.lowerBound == text.startIndex ? " " : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? " " : text[range.upperBound]
            if !before.isLetter, before != "-", !after.isLetter, after != "." || isEnd(text, range.upperBound) {
                found.append(range.lowerBound)
            }
            start = range.upperBound
        }
        return found
    }

    static func isEnd(_ text: String, _ index: String.Index) -> Bool {
        let next = text.index(after: index)
        return next == text.endIndex || text[next].isWhitespace
    }

    /// Every place one of the phrases occurs as words, code included.
    static func all(_ phrases: [String], in scan: Scan) -> [String.Index] {
        phrases.flatMap { phrase -> [String.Index] in
            var found: [String.Index] = []
            var start = scan.plain.startIndex
            while start < scan.plain.endIndex,
                  let range = scan.plain.range(of: phrase, range: start..<scan.plain.endIndex) {
                if Words.bounded(scan.plain, range, phrase), !partOfLonger(scan.plain, range) {
                    found.append(range.lowerBound)
                }
                start = scan.plain.index(after: range.lowerBound)
            }
            return found
        }
    }

    /// `-p` inside `--project-name`, `-f` inside `--file`, `name:` inside `container_name:`.
    static func partOfLonger(_ text: String, _ range: Range<String.Index>) -> Bool {
        guard range.lowerBound > text.startIndex else { return false }
        let before = text[text.index(before: range.lowerBound)]
        return before == "-" || before == "_" || before == "."
    }
}

/// The four default compose file names, found so that `compose.yaml` inside `docker-compose.yaml` does not count.
enum FileNames {
    static func positions(of name: String, in text: String) -> [String.Index] {
        var found: [String.Index] = []
        var start = text.startIndex
        while start < text.endIndex, let range = text.range(of: name, range: start..<text.endIndex) {
            let before = range.lowerBound == text.startIndex ? " " : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? " " : text[range.upperBound]
            if !Words.isWord(before), before != "-", before != ".", !Words.isWord(after), after != "." {
                found.append(range.lowerBound)
            } else if !Words.isWord(before), before != "-", before != ".", after == ".",
                      SourceReader.isEnd(text, range.upperBound) {
                found.append(range.lowerBound)
            }
            start = range.upperBound
        }
        return found
    }

    /// Compose-like file names in the text: `stack.yaml`, `app.yml`; not paths, not override files.
    static func others(in codes: [String]) -> [String] {
        codes.filter { code in
            let lower = code.lowercased()
            return (lower.hasSuffix(".yml") || lower.hasSuffix(".yaml")) && !lower.contains("/")
                && !lower.contains(" ") && !lower.contains("override") && !ProjectNames.defaultFiles.contains(lower)
        }
    }
}
