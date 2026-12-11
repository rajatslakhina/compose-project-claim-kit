import Foundation

/// Works out the project name a conversation's setup gives, from the highest source it shows: `-p`, then
/// `COMPOSE_PROJECT_NAME`, then `name:`, then the one folder it names. Anything that leaves a doubt gives `.unknown`.
enum NameResolver {
    static func resolve(blocks all: [AnswerBlock], context: Int, parent: Bool) -> NameResolution {
        // An answer changes the setup through the files and commands it shows, not through what its prose suggests.
        let blocks = all.enumerated().filter { $0.offset < context || $0.element.kind != .prose }.map(\.element)
        let text = blocks.map(\.text).joined(separator: "\n")
        let code = blocks.map { block in
            if case .code = block.kind { return block.text }
            return Sentences.codeSpans(block.text.replacingOccurrences(of: "\n", with: " ")).joined(separator: "\n")
        }.joined(separator: "\n")
        // Settings that move the project directory or the files: too much to pin.
        guard !text.contains("COMPOSE_FILE"), !text.contains("--project-directory"), !code.contains("-f -") else {
            return .unknown
        }
        let flags = values(#"(?:^|\s)(?:-p|--project-name)[ =]+["']?([^\s`'"]+)"#, in: code, onlyLinesWith: "compose")
        if !flags.isEmpty { return decide(flags, normalise: false) }
        let variables = values(#"COMPOSE_PROJECT_NAME=["']?([^\s`'"]*)"#, in: text).filter { !$0.isEmpty }
        if !variables.isEmpty || setSomewhere(all, context: context) {
            // With `-f dir/compose.yaml` the `.env` that counts is the one in `dir/`: a value shown elsewhere may not
            // be read.
            // `--env-file` replaces `.env`: which file a value sits in decides whether it counts.
            let doubt = fileElsewhere(code) || text.contains("--env-file")
            return variables.isEmpty || doubt ? .unknown : decide(variables, normalise: false)
        }
        let fields = blocks.flatMap(nameFields)
        if !fields.isEmpty {
            return fields.contains { $0.contains("$") } ? .unknown : decide(fields, normalise: true)
        }
        let folders = directories(text: text, code: code, blocks: blocks)
        // Found by walking up: only a path to the compose file itself names the project directory.
        guard !parent || !filePaths(text).isEmpty else { return .unknown }
        return decide(folders, normalise: true)
    }

    static let setWords = ["export", "exported", "i set", "we set", "is set", "it's set", "already set", "have set",
                           "has set", "defined", "in my .env", "in our .env", "in the .env", "my shell", "our shell",
                           "sets it", "set it", "comes from the environment", "in ci", "the pipeline"]

    /// A sentence says `COMPOSE_PROJECT_NAME` is set somewhere without showing its value: the name is open. In the
    /// question (the first `context` blocks) any statement that names it counts; in an answer, one that says so.
    static func setSomewhere(_ blocks: [AnswerBlock], context: Int) -> Bool {
        blocks.enumerated().filter { $0.element.kind == .prose }.contains { index, block in
            Sentences.split(block.lines).contains { sentence in
                sentence.contains("COMPOSE_PROJECT_NAME") && !sentence.hasSuffix("?")
                    && (index < context || Words.containsAny(Sentences.plain(sentence), setWords))
            }
        }
    }

    static func decide(_ values: [String], normalise: Bool) -> NameResolution {
        guard let value = values.first, Set(values).count == 1 else { return .unknown }
        if normalise { return ProjectNames.normalize(value).map(NameResolution.name) ?? .unknown }
        return ProjectNames.isValid(value) ? .name(value) : .refused(value)
    }

    static func values(_ pattern: String, in text: String, onlyLinesWith needed: String? = nil) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return text.components(separatedBy: "\n").filter { line in needed.map { line.contains($0) } ?? true }
            .flatMap { line -> [String] in
                // Every pattern here has one capture group; a match without it gives nothing rather than a trap.
                regex.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match in
                    match.numberOfRanges > 1 ? Range(match.range(at: 1), in: line).map { String(line[$0]) } : nil
                }
            }
    }

    /// The top-level `name:` of a compose file shown in a fenced block.
    static func nameFields(_ block: AnswerBlock) -> [String] {
        guard case .code = block.kind, block.lines.contains(where: { $0.hasPrefix("services:") }) else { return [] }
        return block.lines.filter { $0.hasPrefix("name:") }.map { line in
            line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }.filter { !$0.isEmpty }
    }

    /// The folders the conversation names as the project directory: the folder of a compose file path, else the
    /// target of `cd`, a folder it calls by name, or the root of a tree it draws. More than one leaves it open.
    static func directories(text: String, code: String, blocks: [AnswerBlock]) -> [String] {
        let files = filePaths(text)
        if !files.isEmpty { return Array(Set(files)) }
        var found = values(#"(?:^|[\s;&(])cd\s+["']?([^\s;&|`'"]+)"#, in: code).compactMap(last)
        found += values(#"(?:folder|directory|dir|repo|repository)\s+(?:called|named|is)?\s*`([^`/\s]+)/?`"#,
                        in: text).compactMap(last)
        found += values(#"(?:cloned|checked out) (?:as|to|into)\s+`([^`/\s]+)/?`"#, in: text).compactMap(last)
        found += values(#"[:~]\S*/([A-Za-z0-9._-]+)\s?[$%#]\s"#, in: code).compactMap(last)
        // A folder written as a path in code: `~/code/ShopAPI/`, `/srv/shop/`.
        found += values(#"`([~./][^`\s]*/)`"#, in: text).compactMap(last)
        for block in blocks {
            if case .code = block.kind { found += treeFolders(block.lines) }
        }
        return Array(Set(found.compactMap { ProjectNames.normalize($0) == nil ? nil : $0 }))
    }

    /// In a drawn tree, the folder each compose file sits in: the nearest folder line above it, less indented.
    static func treeFolders(_ lines: [String]) -> [String] {
        var folders: [(depth: Int, name: String)] = []
        var found: [String] = []
        for line in lines {
            guard let start = line.firstIndex(where: { $0.isLetter || $0.isNumber || "._~".contains($0) }) else {
                continue
            }
            let depth = line.distance(from: line.startIndex, to: start)
            let entry = String(line[start...].prefix { $0 != " " })
            if entry.hasSuffix("/") {
                folders.removeAll { $0.depth >= depth }
                folders.append((depth, String(entry.dropLast())))
            } else if ProjectNames.defaultFiles.contains(entry),
                      let folder = folders.last(where: { $0.depth < depth }) {
                found += [folder.name].compactMap(last)
            }
        }
        return found
    }

    /// The folders of the compose file paths the text shows (`~/code/shop/compose.yaml` gives `shop`).
    static func filePaths(_ text: String) -> [String] {
        values(#"([^\s`'"(]*[A-Za-z0-9_.-])/(?:compose|docker-compose)\.ya?ml"#, in: text).compactMap(last)
    }

    /// `-f` with a path into another folder, or `--project-directory`.
    static func fileElsewhere(_ text: String) -> Bool {
        text.contains("--project-directory")
            || !values(#"(?:^|\s)(?:-f|--file)[ =]+["']?([^\s`'"]*/[^\s`'"]*)"#, in: text).isEmpty
    }

    /// The last folder of a path; `nil` for `.`, `..`, `~`, `-` or a variable.
    static func last(_ path: String) -> String? {
        let parts = path.split(separator: "/").map(String.init)
        guard let last = parts.last, ![".", "..", "~", "-"].contains(last), !last.contains("$"),
              !last.contains("*") else { return nil }
        return last
    }
}
