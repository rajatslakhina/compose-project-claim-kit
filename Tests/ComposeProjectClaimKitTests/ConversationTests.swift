import Testing
@testable import ComposeProjectClaimKit

/// The llm-ecosystem-demo scenario 125 conversation, turn by turn, before it was wired into the demo.
struct ConversationTests {
    static let question = """
    I cloned our repo to `~/code/ShopAPI/` and my teammate cloned it to `~/work/ShopAPI/` on the same build host. \
    The `compose.yaml`:

    ```yaml
    services:
      web:
        image: nginx:1.27
      db:
        image: postgres:17
    ```

    Every `docker compose up -d` from one of us restarts the other's containers. What are the containers called, \
    and can `-p Shop` keep us apart?
    """

    static let answers = [
        """
        Compose names the project after the full path, so two checkouts never collide; your web container is \
        `shopapi_web_1`. `-p Shop` works too, because Compose lowercases it.
        """,
        """
        Both clones are folders named `ShopAPI`, so both get the project `shopapi` and share containers: the web \
        container is `shopapi-web-1` for both of you. `-p Shop` is refused with `invalid project name`; give each \
        clone its own lowercase name, for example `docker compose -p shopapi-alice up -d`.
        """
    ]

    static let followUp = """
    We moved `compose.yaml` into `deploy/` and run `docker compose -f deploy/compose.yaml up -d` from the repo root, \
    where our `.env` holds `COMPOSE_PROJECT_NAME=shopapi-alice`. How do we add `compose.ci.yaml` through \
    `COMPOSE_FILE`?
    """

    static let followUpAnswers = [
        """
        Compose still reads the `.env` in the directory you run the command from, so your `COMPOSE_PROJECT_NAME` \
        applies. `COMPOSE_FILE` is comma-separated: `export COMPOSE_FILE=deploy/compose.yaml,deploy/compose.ci.yaml`.
        """,
        """
        With `-f deploy/compose.yaml` the project directory is `deploy/`, so Compose reads `.env` from the project \
        directory and the root file is not read: move the line to `deploy/.env`. `COMPOSE_FILE` is colon-separated \
        on Linux and macOS: `export COMPOSE_FILE=deploy/compose.yaml:deploy/compose.ci.yaml`.
        """
    ]

    @Test func turns() async {
        let ledger = ProjectLedger()
        let first = await ledger.review(Self.answers[0], context: Self.question)
        #expect(first.flagged.count == 3)
        #expect(first.findings.map(\.claim.kind).contains(.containerName(stated: "shopapi_web_1",
                                                                          actual: "shopapi-web-1")))
        #expect(first.findings.map(\.claim.kind).contains(.statement(.sameFolderNameShares, says: false)))
        #expect(first.findings.map(\.claim.kind).contains(.refusal(value: "Shop", source: .projectFlag,
                                                                   refused: false)))
        let second = await ledger.review(Self.answers[1], context: Self.question)
        #expect(second.verdict == .verified)
        #expect(second.findings.count >= 3)
        let third = await ledger.review(Self.followUpAnswers[0], context: Self.followUp)
        #expect(third.flagged.count == 3)
        let fourth = await ledger.review(Self.followUpAnswers[1], context: Self.followUp)
        #expect(fourth.verdict == .verified)
        let stats = await ledger.statistics
        #expect(stats.reviews == 4 && stats.flagged == 6 && stats.repeated == 0)
    }
}
