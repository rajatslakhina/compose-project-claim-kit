import Foundation

/// Reads the project and container names an answer gives for the setup the conversation shows.
enum NameReader {
    static let naming = ["is", "will be", "becomes", "would be", "ends up as", "ends up", "called", "named",
                         "comes out as", "resolves to", "is going to be", "gets", "turns into", "be", "as"]
    static let containerWords = ["container", "containers", "named", "called", "name", "names", "shows up as",
                                 "show up as", "appear as", "appears as", "listed as", "you'll see", "you will see"]
    static let notContainers = ["volume", "volumes", "network", "networks", "image", "images", "tag", "port", "ports",
                                "_default", "label", "labels"]

    /// "The project name will be `shop`": a code span after a naming word in a clause about the project.
    static func projectNames(_ scan: Scan, condition: String?) -> [String] {
        guard Words.contains(scan.plain, "project"), condition.map({ !mentionsSetup($0) }) ?? true,
              !scan.clause.isInstruction,
              Sentences.negationCount(PrecedenceReader.withoutAbsences(scan.clause.prose)) == 0 else { return [] }
        return scan.codes.compactMap { code, range -> String? in
            guard candidate(code) else { return nil }
            let before = String(scan.plain[..<range.lowerBound])
            let after = String(scan.plain[range.upperBound...]).trimmed
            let named = naming.contains { before.trimmed.hasSuffix(" " + $0) || before.trimmed == $0 }
                && Words.contains(before, "project")
            let prefixed = after.hasPrefix("project") && !before.trimmed.hasSuffix("-p")
            guard named || prefixed, !scan.hypothetical(before: range.lowerBound),
                  !["-p", "--project-name", "=", "name:", "compose_project_name"].contains(where: {
                      before.trimmed.hasSuffix($0)
                  }) else { return nil }
            return code
        }
    }

    /// A condition that sets something up ("If you set `COMPOSE_PROJECT_NAME=shop`") makes the clause hypothetical.
    static func mentionsSetup(_ condition: String) -> Bool {
        !SourceReader.mentions(Scan(Clause(condition))).isEmpty || condition.contains("=")
            || Words.containsAny(Sentences.plain(condition), setupWords)
    }

    static let setupWords = ["rename", "renamed", "move", "moved", "cd", "run it from", "clone", "cloned", "pass",
                             "set"]

    static func candidate(_ code: String) -> Bool {
        let lower = code.lowercased()
        return !code.isEmpty && code.count <= 64 && !code.hasPrefix("-") && !code.contains("/") && !code.contains(":")
            && !code.contains("=") && !code.contains("$") && !lower.hasSuffix(".yml") && !lower.hasSuffix(".yaml")
            && !lower.hasSuffix(".env") && lower != ".env"
            && code.range(of: #"[-_]\d+$"#, options: .regularExpression) == nil
            && !["compose", "docker", "name", "project", "docker compose"].contains(lower)
            && code.allSatisfy { $0.isLetter || $0.isNumber || "._- ".contains($0) }
    }

    /// Container names written as code in a clause about containers: `shop-web-1`, `shop_web_1`,
    /// `<project>-<service>-1`.
    static func containerNames(_ scan: Scan) -> [String] {
        guard scan.match(containerWords) != nil, scan.match(notContainers, code: true) == nil,
              !scan.clause.isInstruction,
              Sentences.negationCount(PrecedenceReader.withoutAbsences(scan.clause.prose)) == 0 else { return [] }
        return scan.codes.map(\.code).filter { code in
            code.range(of: Self.containerPattern, options: .regularExpression) != nil
                && (code.contains("<") || code.filter { $0 == "-" || $0 == "_" }.count >= 2)
                && !code.lowercased().hasSuffix(".yml") && !code.lowercased().hasSuffix(".yaml")
        }
    }

    static let containerPattern = #"^[A-Za-z0-9<>._-]+[-_](\d+|<n>|<number>|<index>|n|N)$"#

    /// The name Compose gives the container `stated` stands for, or `nil` when the setup does not pin it. The
    /// separator is always a hyphen; the project part is the setup's name when it has one.
    static func actualContainer(_ stated: String, scene: ProjectScene) -> String?? {
        guard let sep = stated.range(of: #"[-_][^-_]+$"#, options: .regularExpression) else { return nil }
        let number = String(stated[stated.index(after: sep.lowerBound)...])
        let body = String(stated[..<sep.lowerBound])
        let underscore = stated[sep.lowerBound] == "_"
        let known = scene.knownNames.compactMap { resolution -> String? in
            if case let .name(name) = resolution { return name }
            return nil
        }
        // A placeholder (`<project>_<service>_1`) says only which separator is used.
        if stated.contains("<") {
            return underscore ? .some(stated.replacingOccurrences(of: "_", with: "-")) : .some(nil)
        }
        let service = scene.services.sorted { $0.count > $1.count }.first { svc in
            body.hasSuffix("-" + svc) || body.hasSuffix("_" + svc)
        }
        let project = service.map { String(body.dropLast($0.count + 1)) }
        if let service, let project {
            let expected = known.map { "\($0)-\(service)-\(number)" }
            if expected.contains(stated) { return .some(nil) }
            if let name = known.first { return .some("\(name)-\(service)-\(number)") }
            return underscore ? .some("\(project)-\(service)-\(number)") : nil
        }
        // No service known: the project part is judged when the setup pins the name.
        if !underscore, let name = known.first, let last = body.split(separator: "-").last, body.contains("-") {
            return known.contains { stated.hasPrefix($0 + "-") } ? .some(nil) : .some("\(name)-\(last)-\(number)")
        }
        guard underscore, body.contains("_") else { return nil }
        let parts = body.split(separator: "_")
        return .some(parts.joined(separator: "-") + "-" + number)
    }
}
