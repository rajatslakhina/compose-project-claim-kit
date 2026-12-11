import Foundation
@testable import ComposeProjectClaimKit

let checker = ProjectClaimChecker()

/// Answer sets written by agents that saw only the fact sheet (`Scripts/oracle/FACTS.md`), never the code.
enum Blind {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    static func report(_ item: Item) -> ProjectReport {
        checker.check(item.answer, context: item.question)
    }
}

/// A question that puts a turn on Compose projects.
let compose = "How does `docker compose` pick the project name and the compose file?"

func verdict(_ answer: String, context: String = compose) -> ProjectReport.Verdict {
    checker.check(answer, context: context).verdict
}

func kinds(_ answer: String, context: String = compose) -> [ProjectClaim.Kind] {
    checker.claims(in: answer, context: context).map(\.kind)
}
