import Testing
@testable import ComposeProjectClaimKit

/// One true and one false phrasing per rule, as the reader should see them.
struct RuleTests {
    @Test func precedence() {
        #expect(verdict("`-p` overrides `COMPOSE_PROJECT_NAME`.") == .verified)
        #expect(verdict("The top-level `name:` takes precedence over `COMPOSE_PROJECT_NAME`.") == .wrong)
        #expect(verdict("`name:` is overridden by `COMPOSE_PROJECT_NAME`.") == .verified)
        #expect(verdict("The folder name loses to `name:`.") == .verified)
        #expect(verdict("`COMPOSE_PROJECT_NAME` in the shell beats `COMPOSE_PROJECT_NAME` in `.env`.") == .verified)
        #expect(verdict("A `COMPOSE_PROJECT_NAME` in `.env` beats an exported `COMPOSE_PROJECT_NAME`.") == .wrong)
        #expect(verdict("`name:` does not override `-p`.") == .verified)
        #expect(verdict("`-p` does not override `name:`.") == .wrong)
        #expect(verdict("Order: `-p` > `COMPOSE_PROJECT_NAME` > `name:` > folder name.") == .verified)
        #expect(verdict("From lowest to highest: folder name, then `name:`, then `COMPOSE_PROJECT_NAME`, then `-p`.")
            == .verified)
        #expect(verdict("`name:` is only used if `COMPOSE_PROJECT_NAME` is not set.") == .verified)
        #expect(verdict("Compose uses the folder name unless `name:` is set.") == .verified)
        #expect(verdict("When `COMPOSE_PROJECT_NAME` is set, it overrides the folder name.") == .verified)
        #expect(verdict("When you pass `-p`, the `name:` field is ignored.") == .verified)
        #expect(verdict("Without `name:`, Compose uses the folder name.") == .verified)
        #expect(kinds("Without `name:`, `-p` or `COMPOSE_PROJECT_NAME`, Compose uses the folder name.").count == 3)
        #expect(verdict("Without `-p`, the project is named after the folder name.") == .verified)
        #expect(verdict("The project is `x` as long as `.env` doesn't set `COMPOSE_PROJECT_NAME`.") == .noClaims)
        #expect(verdict("`compose.yaml` is preferred over `docker-compose.yml`.") == .verified)
        #expect(verdict("Compose prefers `docker-compose.yaml` over `docker-compose.yml`.") == .wrong)
        #expect(verdict("`-f` wins over `COMPOSE_FILE`.") == .verified)
        #expect(verdict("The project will be `x`: the value in `.env` outranks the exported variable.")
            == .wrong)
        let both = "Both `docker-compose.yml` and `docker-compose.yaml` exist. Which does `docker compose up` use?"
        #expect(verdict("It picks `docker-compose.yaml`.", context: both) == .wrong)
        #expect(verdict("It picks `docker-compose.yml`.", context: both) == .verified)
        #expect(verdict("If a `compose.yaml` were there, it would use `compose.yaml`.", context: both) == .noClaims)
        #expect(verdict("`compose.yml`, since it comes before `compose.yaml` in the lookup order.") == .wrong)
        #expect(verdict("You might think `name:` overrides `-p`.") == .noClaims)
        #expect(verdict("`name:` never overrides `-p`, and nothing beats it.") == .verified)
        #expect(verdict("`name:` never overrides `-p` and nothing beats it.") == .noClaims)
        #expect(verdict("After `mkdir -p app`, the `name:` beats the folder name.") == .verified)
        #expect(verdict("`docker run -p 8080:80` overrides `name:`.") == .noClaims)
        #expect(verdict("If you pass `-p`, Compose replaces the folder name.") == .verified)
        #expect(verdict("Some say \u{201C}`name:` beats `-p`\u{201D} in tutorials.") == .noClaims)
        #expect(verdict("Compose\u{2019}s `-p` overrides `name:`.") == .verified)
    }

    @Test func lists() {
        let ordered = "Compose checks in this order:\n\n1. `-p`\n2. `COMPOSE_PROJECT_NAME`\n3. `name:`\n4. the folder name"
        #expect(kinds(ordered).count == 6)
        #expect(verdict(ordered) == .verified)
        let wrong = "Priority, highest first:\n- `name:`\n- `-p`\n\nThat is all."
        #expect(verdict(wrong) == .wrong)
        #expect(verdict("Things to know:\n- `name:`\n- `-p`") == .noClaims)
    }

    @Test func validation() {
        #expect(verdict("`-p` with uppercase letters is refused with `invalid project name`.") == .verified)
        #expect(verdict("Compose lowercases `COMPOSE_PROJECT_NAME` for you.") == .wrong)
        #expect(verdict("A folder name with dots is refused.") == .wrong)
        #expect(verdict("The folder name is lowercased.") == .verified)
        #expect(verdict("`name: My.App` is normalised to `myapp`.") == .verified)
        #expect(verdict("`-p MyApp` errors out and is not lowercased.") == .noClaims)
        #expect(verdict("`-p` with capitals isn't refused.") == .wrong)
        #expect(verdict("`-p 2024q4` is refused.") == .wrong)
        #expect(verdict("`-p Shop` works.") == .wrong)
        #expect(verdict("The folder name `_lead` is refused.") == .wrong)
        #expect(verdict("`-p shop` works.") == .verified)
        #expect(verdict("`-p 2024` is refused.") == .wrong)
        #expect(verdict("Project names must start with a letter.") == .wrong)
        #expect(verdict("Project names must start with a letter or number.") == .verified)
    }

    @Test func discovery() {
        #expect(verdict("Compose picks up `compose.yaml` automatically.") == .verified)
        #expect(verdict("Compose doesn't pick up `stack.yaml` automatically.") == .verified)
        #expect(verdict("Compose picks up `stack.yaml` automatically.") == .wrong)
        #expect(verdict("Compose only looks for `docker-compose.yml` by default.") == .wrong)
        #expect(verdict("Use `-f stack.yaml`; Compose reads it then.") == .noClaims)
        #expect(verdict("Compose only looks in the current directory for the compose file.") == .wrong)
        #expect(verdict("From a subfolder, Compose walks up and finds the compose file in a parent directory.")
            == .verified)
    }

    @Test func facts() {
        #expect(verdict("With several `-f` files, the last file's `name:` wins.") == .verified)
        #expect(verdict("With several `-f` files, the first file's `name:` wins.") == .wrong)
        #expect(verdict("Two folders with the same name share one project.") == .verified)
        #expect(verdict("Two checkouts in different paths get separate projects.") == .wrong)
        #expect(verdict("With both `compose.yaml` and `docker-compose.yml`, Compose merges them.") == .wrong)
        #expect(verdict("With both `compose.yaml` and `docker-compose.yml`, Compose errors out.") == .wrong)
        #expect(verdict("With both `compose.yaml` and `docker-compose.yml`, Compose prints a warning.") == .verified)
        #expect(verdict("Compose reads `.env` from the project directory.") == .verified)
        #expect(verdict("Compose reads `.env` from the current working directory.") == .wrong)
        #expect(verdict("`--project-directory` changes where `.env` is read.") == .verified)
        #expect(verdict("`--env-file` replaces the project `.env`.") == .verified)
        #expect(verdict("`--env-file` is read in addition to `.env`.") == .wrong)
        #expect(verdict("An `--env-file` path is relative to the compose file.") == .wrong)
        #expect(verdict("An `--env-file` path is resolved relative to the current directory.") == .verified)
        #expect(verdict("You can pass `--env-file` more than once.") == .verified)
        #expect(verdict("`COMPOSE_FILE` can't be set in `.env`.") == .wrong)
        #expect(verdict("`COMPOSE_PROJECT_NAME` in `.env` sets the project name.") == .verified)
        #expect(verdict("`name:` supports `${VAR}` interpolation.") == .verified)
        #expect(verdict("Container names use underscores as the separator.") == .wrong)
        #expect(verdict("Container names use hyphens as the separator.") == .verified)
    }

    @Test func separators() {
        #expect(verdict("`COMPOSE_FILE` is colon-separated.") == .verified)
        #expect(verdict("`COMPOSE_FILE` is a comma-separated list.") == .wrong)
        #expect(verdict("`COMPOSE_FILE` is not semicolon-separated on macOS.") == .verified)
        #expect(verdict("`COMPOSE_FILE` uses `;` unless `COMPOSE_PATH_SEPARATOR` changes it.") == .noClaims)
        #expect(verdict("Set it like this:\n\n```bash\nexport COMPOSE_FILE=a.yml,b.yml\n```") == .wrong)
        #expect(verdict("```bash\nls\n```\n\n```bash\nexport COMPOSE_FILE=a.yml,b.yml\n```") == .wrong)
        #expect(verdict("Don't do this:\n\n```bash\nexport COMPOSE_FILE=a.yml,b.yml\n```") == .noClaims)
        #expect(verdict("Write `COMPOSE_FILE=a.yml;b.yml` in `.env`.") == .wrong)
        #expect(verdict("Never write `COMPOSE_FILE=a.yml;b.yml`.") == .noClaims)
        #expect(SeparatorReader.badValues("COMPOSE_FILE=a.yml:b.yml") == [])
        #expect(SeparatorReader.badValues("COMPOSE_PATH_SEPARATOR=, COMPOSE_FILE=a.yml,b.yml") == [])
    }
}
