import Testing
@testable import ComposeProjectClaimKit

/// True statements about things next to project naming and discovery: none of them is a claim this kit judges.
struct AdjacentTests {
    static let sentences = [
        "In Compose v1, containers were named `app_web_1`.",
        "`docker run --name web nginx` sets the container name to `web`.",
        "`container_name: web` fixes the name, so you can't scale that service.",
        "`docker stack deploy -c compose.yaml shop` names the stack `shop`.",
        "`mkdir -p ~/code/shop` creates the folder and its parents.",
        "`docker run -p 8080:80 nginx` publishes port 80 on 8080.",
        "`docker compose logs -f web` follows the web service's logs.",
        "The default network is `shop_default`.",
        "The named volume is `shop_pgdata`.",
        "`docker compose -f a.yaml -f b.yaml up` merges the files, and later values override earlier ones.",
        "`env_file:` in a service sets variables inside the container, not for the compose file itself.",
        "A Node app loads `.env` with the dotenv package from its current working directory.",
        "On Windows, `COMPOSE_FILE` separates files with `;`.",
        "`docker build -t MyApp .` fails because image names must be lowercase.",
        "Kubernetes namespaces must be lowercase and are refused otherwise.",
        "`include:` paths are resolved relative to the compose file that includes them.",
        "`docker compose ps` lists the containers of the current project.",
        "`docker compose down -v` also removes the named volumes."
    ]

    @Test func quiet() {
        let context = "A few `docker compose` questions about our setup."
        let read = Self.sentences.filter { !checker.check($0, context: context).findings.isEmpty }
        #expect(read.isEmpty, "read: \(read)")
    }
}

/// Sibling kits' answers this kit read wrongly in the cross-kit pass: "changes to `compose.yaml`" is not discovery.
struct SiblingAnswerTests {
    @Test func compose() {
        let context = "Does `docker compose restart` apply my edits?"
        #expect(checker.check("`docker compose restart` only stops and starts the existing containers; it doesn't "
                              + "recreate them, so changes to `compose.yaml` aren't picked up.", context: context)
            .flagged.isEmpty)
        #expect(checker.check("Compose looks for `app/Dockerfile.dev`, so the file next to compose.yaml isn't found.",
                              context: context).flagged.isEmpty)
    }
}
