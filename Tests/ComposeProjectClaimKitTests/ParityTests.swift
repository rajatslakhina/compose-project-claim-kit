import Foundation
import Testing
@testable import ComposeProjectClaimKit

/// The kit's rules against every case Compose 2.32.4 was run on (`Scripts/oracle/project.json`, `extra.json`).
struct ParityTests {
    struct Case: Decodable {
        let `case`: String
        let rc: Int?
        let name: String?
        let services: [String]?
        /// `${X}` and `${Y}` per service: which `.env` arrived.
        let values: [String: [String: String?]]?
        let containers: [String]?

        func value(_ key: String) -> String? {
            values?.values.first?[key] ?? nil
        }
    }

    static func load(_ name: String) throws -> [Case] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Oracle") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
    }

    /// Folder names and `name:` are normalised; `-p` and `COMPOSE_PROJECT_NAME` are taken as they are or refused.
    @Test func names() throws {
        let cases = try Self.load("project")
        var checked = 0
        for item in cases {
            let parts = item.case.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, !["empty", "variable", "two-files", "second-only"].contains(parts[1]),
                  !parts[1].hasPrefix("same-basename") else { continue }
            let value = parts[1]
            switch parts[0] {
            case "dir", "field":
                #expect(item.rc == 0 && ProjectNames.normalize(value) == item.name, "\(item.case)")
            case "p", "shell", "dotenv":
                #expect(ProjectNames.isValid(value) == (item.rc == 0), "\(item.case)")
                if item.rc == 0 { #expect(item.name == value) }
            default:
                continue
            }
            checked += 1
        }
        #expect(checked == 45)
        #expect(ProjectNames.normalize("!!!") == nil)
        #expect(!ProjectNames.isValid(""))
    }

    /// Every pair of name sources, and the default file names two at a time.
    @Test func orders() throws {
        let cases = try Self.load("project")
        let sources: [String: ProjectSource] = ["p": .projectFlag, "shell": .shellVariable, "dotenv": .dotenvVariable,
                                                "field": .nameField, "dir": .directory]
        var pairs = 0
        for item in cases where item.case.hasPrefix("pair:") && item.case != "pair:all" {
            let names = item.case.dropFirst(5).split(separator: "+").map(String.init)
            guard let first = sources[names[0]], let second = sources[names[1]], let won = item.name else { continue }
            #expect(first.beats(second) == won.hasPrefix(names[0]), "\(item.case)")
            pairs += 1
        }
        #expect(pairs == 10)
        var files = 0
        for item in cases where item.case.hasPrefix("both:") {
            let names = item.case.dropFirst(5).split(separator: "+").map(String.init)
            guard let first = ProjectSource.file(named: names[0]), let second = ProjectSource.file(named: names[1]),
                  let used = item.services?.first else { continue }
            #expect(first.beats(second) == (used == names[0].replacingOccurrences(of: ".", with: "_")
                .replacingOccurrences(of: "-", with: "_")), "\(item.case)")
            files += 1
        }
        #expect(files == 6)
        #expect(try Self.facts(cases + Self.load("extra")) == 31)
        #expect(cases.first { $0.case == "alone:stack.yaml" }?.rc == 14)
        #expect(cases.first { $0.case == "cf:colon" }?.services == ["alpha", "beta"])
        #expect(cases.first { $0.case == "cf:comma" }?.rc == 14)
    }

    /// Every fact's truth against the cases that settle it; returns how many cases were asserted.
    static func facts(_ cases: [Case]) -> Int {
        var asserted = 0
        func with(_ name: String, _ check: (Case) -> Bool) {
            guard let item = cases.first(where: { $0.case == name }) else {
                Issue.record("missing case \(name)")
                return
            }
            #expect(check(item), "\(name)")
            asserted += 1
        }
        func truth(_ fact: ProjectFact) -> Bool { fact.truth }
        with("field:two-files") { $0.name == "secondzq1211" && truth(.lastNameFieldWins) }
        with("dir:same-basename-a") { $0.name == "webzq1211" && truth(.sameFolderNameShares) }
        with("dir:same-basename-b") { $0.name == "webzq1211" }
        for both in cases where both.case.hasPrefix("both:") || both.case == "all-four" {
            with(both.case) { $0.rc == 0 && $0.services?.count == 1 && !truth(.defaultFilesMerged)
                && !truth(.defaultFilesError) && truth(.defaultFilesWarn) }
        }
        with("all-four") { $0.services == ["compose_yaml"] }
        with("parent:one-up") { $0.name == "rootzq1211" && truth(.parentSearch) }
        with("parent:three-up") { $0.name == "rootzq1211" }
        with("f:sub-from-parent") { $0.value("X") == "filedir" && truth(.dotenvFromProjectDirectory)
            && $0.name == "subzq1211" && !truth(.nameFromWorkingDirectory) }
        with("f:sub-no-env-there") { $0.value("X") == "unset" }
        with("parent:env") { $0.value("X") == "cwd" }
        with("parent:env-root-only") { $0.value("X") == "project" }
        with("pd:with-f") { $0.value("X") == "projectdir" && $0.name == "pdzq1211" && truth(.projectDirectoryFlagMoves) }
        with("envfile:replaces") { $0.value("X") == "custom" && $0.value("Y") == "unset"
            && truth(.envFileReplacesDotenv) }
        with("envfile:twice") { $0.value("Y") == "more" && truth(.envFileRepeatable) }
        with("envfile:missing") { $0.rc == 15 }
        with("envfile:relative-to-cwd") { $0.value("X") == "cwdrelative" && truth(.envFileRelativeToWorkingDirectory) }
        with("envfile:name") { $0.name == "zq1211n" }
        with("cf:dotenv") { $0.services == ["alpha", "beta"] && truth(.composeFileInDotenv) }
        with("cf:semicolon") { $0.rc == 14 }
        with("cf:separator-semicolon") { $0.services == ["alpha", "beta"] }
        with("cf:against-f") { $0.services == ["plain"] && ProjectSource.fileFlag.beats(.composeFileVariable) == true }
        with("dotenv:zq1211app") { $0.name == "zq1211app" && truth(.dotenvSetsProjectName) }
        with("field:variable") { $0.name == "shop-dev" && truth(.nameFieldSubstitution) }
        with("p:9zq1211") { $0.name == "9zq1211" && truth(.leadingDigitAllowed) }
        with("containers:names") { $0.containers == ["nameszq1211-web-1", "nameszq1211-web-2"]
            && truth(.hyphenatedContainerNames) }
        return asserted
    }

    @Test func sourceOrder() {
        #expect(ProjectSource.variable.beats(.shellVariable) == nil)
        #expect(ProjectSource.variable.beats(.nameField) == true)
        #expect(ProjectSource.directory.beats(.variable) == false)
        #expect(ProjectSource.projectFlag.beats(.composeYaml) == nil)
        #expect(ProjectSource.fileFlag.beats(.composeFileVariable) == true)
        #expect(ProjectSource.composeYaml.refusesInvalidNames == nil)
        #expect(ProjectSource.projectFlag.fileName == nil)
        #expect(ProjectSource.dockerComposeYaml.fileName == "docker-compose.yaml")
    }

    /// Container names from `create --scale web=2`.
    @Test func containers() throws {
        let extra = try Self.load("extra")
        #expect(extra.count == 6)
        let scene = checker.scene(for: "x", context: "```yaml\nname: nameszq1211\nservices:\n  web:\n    image: a\n```")
        #expect(NameReader.actualContainer("nameszq1211-web-1", scene: scene) == .some(nil))
        #expect(NameReader.actualContainer("nameszq1211_web_2", scene: scene) == .some("nameszq1211-web-2"))
    }
}
