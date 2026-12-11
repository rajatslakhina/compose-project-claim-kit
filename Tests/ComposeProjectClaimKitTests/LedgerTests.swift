import Testing
@testable import ComposeProjectClaimKit

struct LedgerTests {
    @Test func conversation() async {
        let ledger = ProjectLedger()
        let first = await ledger.review("`name:` overrides `COMPOSE_PROJECT_NAME`.", context: compose)
        #expect(first.verdict == .wrong)
        // A later turn without its own marker keeps only a repeat of the flagged mistake.
        let second = await ledger.review("Again: `name:` overrides `COMPOSE_PROJECT_NAME`. And `-p` beats `name:`.",
                                         context: "Thanks!")
        #expect(second.flagged.count == 1)
        #expect(second.repeatedCount == 1)
        #expect(second.findings.count == 1)
        let stats = await ledger.statistics
        #expect(stats.reviews == 2 && stats.flagged == 2 && stats.repeated == 1 && stats.claims == 2)
        await ledger.forget()
        let fresh = await ledger.review("`name:` overrides `COMPOSE_PROJECT_NAME`.", context: "And then?")
        #expect(fresh.findings.isEmpty)
        let marked = await ledger.review("`name:` overrides `COMPOSE_PROJECT_NAME`.", context: compose)
        #expect(marked.repeatedCount == 0)
    }

    @Test func report() {
        let report = ProjectReport(findings: [])
        #expect(report.verdict == .noClaims)
        #expect(report.summary == "noClaims: 0 claim(s), 0 wrong")
        #expect(ProjectFinding.Severity.holds < .wrong)
        let wrong = checker.check("`name:` overrides `-p`. `name:` beats `-p`.", context: compose)
        #expect(wrong.corrections.count == 1)
        #expect(checker.claims(in: "`-p` overrides `name:`.", context: compose).count == 1)
        let unjudged = ProjectClaim(kind: .precedence(winner: .variable, loser: .shellVariable, says: true),
                                    sentence: "s")
        #expect(checker.judge(unjudged) == nil)
        #expect(checker.judge(ProjectClaim(kind: .validation(.composeYaml, refuses: true), sentence: "s")) == nil)
        let keys = [ProjectClaim.Kind.statement(.parentSearch, says: true),
                    .precedence(winner: .projectFlag, loser: .nameField, says: true),
                    .validation(.projectFlag, refuses: true), .refusal(value: "a", source: .projectFlag, refused: true),
                    .discovery(file: "a.yml", says: true), .separator(":", says: true),
                    .projectName(stated: "a", actual: "a"), .containerName(stated: "a-b-1", actual: "a-b-1"),
                    .composeFileValue("a.yml,b.yml")]
        #expect(Set(keys.map { ProjectClaim(kind: $0, sentence: "").repeatKey }).count == keys.count)
        for fact in ProjectFact.allCases { #expect(!Wording.fact(fact).isEmpty) }
        // The README, the SVGs and the log quote these counts.
        #expect(ProjectFact.allCases.count == 17)
        #expect(ProjectSource.allCases.count == 12)
        #expect(Wording.refusal("Shop", source: .projectFlag, refused: false).contains("valid"))
        #expect(Wording.refusal("_x", source: .directory, refused: false).contains("`x`"))
        #expect(Wording.refusal("!!", source: .directory, refused: false).contains("`!!`"))
        #expect(Wording.precedence(winner: .fileFlag, loser: .composeYaml).contains("COMPOSE_FILE"))
        #expect(Wording.validation(.directory).contains("silently"))
    }
}
