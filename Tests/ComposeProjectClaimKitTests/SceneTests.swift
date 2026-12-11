import Testing
@testable import ComposeProjectClaimKit

/// Which turns are read at all, and which facts a turn's setup leaves unjudged.
struct SceneTests {
    @Test func gate() {
        #expect(verdict("`name:` beats the folder name.", context: "How do I name a Jetpack Compose screen?")
            == .noClaims)
        #expect(verdict("`name:` beats the folder name.", context: "What is my project called?") == .noClaims)
        #expect(verdict("`name:` beats the folder name.", context: "In Compose v1 how were names chosen?") == .noClaims)
        #expect(verdict("`COMPOSE_FILE` uses `;` as the separator.", context: "On Windows, docker compose?")
            == .noClaims)
        #expect(verdict("The Xcode project name comes first; `name:` beats the folder name in Docker Compose.",
                        context: "docker compose and xcode") == .verified)
        #expect(verdict("The Xcode project name beats the folder name.", context: "docker compose and xcode")
            == .noClaims)
    }

    @Test func silencedFacts() {
        let parent = "I run `docker compose up` from a subfolder of the repo."
        #expect(verdict("Compose reads `.env` from the current working directory.", context: parent) == .noClaims)
        #expect(verdict("The project name comes from the directory you ran it from.", context: parent) == .wrong)
        #expect(verdict("The project name comes from the directory you ran it from.") == .noClaims)
        let envFile = "I run `docker compose --env-file ci.env up`."
        #expect(verdict("`COMPOSE_PROJECT_NAME` in `.env` is ignored.", context: envFile) == .noClaims)
        #expect(verdict("`COMPOSE_FILE` in `.env` is ignored.", context: envFile) == .noClaims)
        #expect(verdict("Compose reads `.env` from the current working directory; `--env-file x` changes that.")
            == .wrong)
        // Blind set 5 crashed here: parent-directory words with a bare `-f` read a capture group the pattern lacked.
        let bare = "From a subfolder I run `docker compose -f compose.yaml up`."
        #expect(checker.scene(for: "x", context: bare).parentDiscovery == false)
        #expect(NameResolver.values(#"(?:^|\s)-f "#, in: "docker compose -f x").isEmpty)
        let elsewhere = "From the parent folder I run `docker compose -f sub/compose.yaml up`."
        #expect(checker.scene(for: "x", context: elsewhere).parentDiscovery == false)
        #expect(verdict("Compose reads `.env` from the directory you ran the command from.", context: elsewhere)
            == .wrong)
    }
}
