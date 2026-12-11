import ComposeProjectClaimKit
import Foundation

/// `ComposeProjectClaimDemo --set answers.json` prints each item's verdict and findings (for answer sets written
/// blind); with no arguments it runs the demo scenario.
let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--set" {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let checker = ProjectClaimChecker()
    for item in try JSONDecoder().decode([Item].self, from: data) {
        let report = checker.check(item.answer, context: item.question)
        print("\(item.id) \(item.kind) \(report.verdict.rawValue)")
        for finding in report.findings {
            print("    \(finding.severity) \(describe(finding.claim.kind)) <- \(finding.claim.sentence.prefix(150))")
        }
    }
    exit(0)
}

func describe(_ kind: ProjectClaim.Kind) -> String {
    switch kind {
    case let .statement(fact, says): "\(fact.rawValue), stated \(says)"
    case let .precedence(winner, loser, says):
        "\(winner.rawValue) \(says ? "beats" : "does not beat") \(loser.rawValue)"
    case let .validation(source, refuses): "an invalid \(source.rawValue) is \(refuses ? "refused" : "normalised")"
    case let .refusal(value, source, refused):
        "`\(value)` via \(source.rawValue) is \(refused ? "refused" : "accepted")"
    case let .discovery(file, says): "`\(file)` is \(says ? "" : "not ")found without -f"
    case let .separator(character, says): "COMPOSE_FILE \(says ? "splits" : "does not split") on `\(character)`"
    case let .projectName(stated, _): "project name `\(stated)`"
    case let .containerName(stated, _): "container name `\(stated)`"
    case let .composeFileValue(value): "COMPOSE_FILE=\(value)"
    }
}

func show(_ title: String, _ text: String, context: String) {
    let report = checker.check(text, context: context)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        print("  \(finding.severity == .holds ? "ok   " : "WRONG") \(describe(finding.claim.kind))")
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}

let checker = ProjectClaimChecker()
print("ComposeProjectClaimKit demo: what an answer says about how Compose finds and names a project")
print("")
for (title, text) in answers { show(title, text, context: question) }
for (title, text) in followUpAnswers { show(title, text, context: followUp) }

let scene = checker.scene(for: answers[0].text, context: question)
print("What the question pins: project \(scene.before), services \(scene.services.sorted())")
for name in ["ShopAPI", "Shop.API", "_shop", "2024q4"] {
    let folder = ProjectNames.normalize(name) ?? "nothing"
    let flag = ProjectNames.isValid(name) ? "accepted" : "refused"
    print("  `\(name)`: as a folder or name: gives `\(folder)`; with -p it is \(flag)")
}
print("")

let ledger = ProjectLedger()
_ = await ledger.review(answers[0].text, context: question)
let again = await ledger.review("Again: `-p Shop` works because Compose lowercases it.",
                                context: "So `-p Shop` is fine for `docker compose`?")
let stats = await ledger.statistics
print("Ledger, two turns: the second turn repeats a flagged claim (\(again.repeatedCount) repeated)")
print("  reviews \(stats.reviews), claims \(stats.claims), flagged \(stats.flagged), repeated \(stats.repeated)")
