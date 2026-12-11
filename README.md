# ComposeProjectClaimKit

Ask a chat model why your containers are called `api-web-1` instead of `shop-web-1`, and the answer often sounds
right and is not. "Compose lowercases `-p MyApp` for you" (it stops with `invalid project name`). "The `name:` in the
file beats `COMPOSE_PROJECT_NAME`" (the other way round). "Compose reads `.env` from the directory you run it in"
(not with `-f sub/compose.yaml`: it reads `sub/.env`). "`COMPOSE_FILE` is comma-separated" (on Linux and macOS it is
`:`). "Your container will be `shop_web_1`" (that was Compose v1; v2 writes `shop-web-1`). Each of these sends
someone to the wrong folder or the wrong flag, and two clones of the same repo keep stopping each other's
containers.

ComposeProjectClaimKit reads what an answer says about how Docker Compose **finds and names a project** and checks
each claim against what Compose 2.32.4 actually did. It is part of the
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway) ecosystem of Swift packages
for checking LLM answers.

![Architecture](Screenshots/architecture.svg)

## What it checks

| Kind | Example | How it is judged |
| --- | --- | --- |
| Order of sources | "`name:` overrides `COMPOSE_PROJECT_NAME`" | the measured order of the 5 name sources and of the ways files are chosen |
| Invalid names | "`-p MyApp` is lowercased" | `-p` and `COMPOSE_PROJECT_NAME` refuse; the folder name and `name:` are normalised |
| A value refused or accepted | "`-p 2024q4` is refused" | the same rule applied to the value shown |
| Default files | "Compose only looks for `docker-compose.yml`" | the four default names, and which one wins |
| General facts | "Two clones in different paths never collide" | 17 measured facts (parent search, `.env` placement, `--env-file`, `COMPOSE_FILE` in `.env`, ...) |
| Project name for the setup | "The project is `ShopAPI`" | the name Compose gives the setup the question shows, when the turn pins it |
| Container names | "`shopapi_web_1`" | `<project>-<service>-<number>` with hyphens, and the project part |
| The answer's own code | `export COMPOSE_FILE=a.yml,b.yml` | `,` and `;` are not separators on Linux and macOS |

Every rule comes from a measurement. `Scripts/oracle/project.py` (101 cases) and `extra.py` (6 cases) ran
`docker compose ... config --format json` in a clean environment (only `HOME`, `PATH` and `DOCKER_HOST`), one fresh
directory tree per case, and recorded the exit code, the project name, which files were read (each candidate file
defines a differently named service) and which `.env` values arrived. Only the container-name case touched the
daemon (`create --scale web=2`, then `down`). `Scripts/oracle/FACTS.md` is the fact sheet. `ParityTests` asserts the
normalise/refuse rules against all 45 single-source name cases, the source order against all 10 name pairs and 6 file
pairs, and each of the 17 facts against the 31 records that settle it (`.env` under `-f`, `--project-directory` and
parent search, `--env-file`, `COMPOSE_FILE`, two `name:` fields, same folder names, container names...). The other
records (stdin, `name:` built from `.env` variables, the nearest parent, an override file next to a parent) are kept
but not asserted.

Some of what the measurements showed:

- The project name comes from `-p`, then `COMPOSE_PROJECT_NAME` in the shell, then `COMPOSE_PROJECT_NAME` in `.env`,
  then the top-level `name:` (the last `-f` file that sets one), then the project directory's name. All ten pairs
  were measured.
- The folder name and `name:` are cleaned up silently: `My.App` gives `myapp`, `_lead` gives `lead`, an accented
  letter is dropped. `-p`, shell `COMPOSE_PROJECT_NAME` and `.env` `COMPOSE_PROJECT_NAME` are not: `MyApp`, `my.app`,
  `_x` and `-x` all stop the command with exit 15. A leading digit (`9app`) is fine everywhere.
- With two default files in one folder Compose uses one, in the order `compose.yaml`, `compose.yml`,
  `docker-compose.yml`, `docker-compose.yaml` (so `.yml` beats `.yaml` for the `docker-compose` names), and warns.
- With no file in the current directory Compose walks up to the nearest parent that has one, and that folder names
  the project. In that case a `.env` in the current directory is read first, if there is one.
- With `-f sub/compose.yaml`, `sub/.env` is read and the current directory's `.env` is not, even when `sub/` has none.
- `--env-file` replaces `.env` (keys only in `.env` are unset), is relative to the current directory, can be repeated,
  and fails when the file is missing.
- `COMPOSE_FILE` splits on `:` on macOS; `a.yaml;b.yaml` and `a.yaml,b.yaml` are read as one file name. It works from
  `.env` too, and `-f` overrides it.

Scope: Compose v2 on Linux and macOS. A turn that names Compose v1, `--compatibility`, Windows, `docker stack` or
podman is not judged at all, because some of these rules differ there. How several `-f` files merge belongs to
ComposeMergeClaimKit, env-file line syntax to EnvFileClaimKit, relative paths inside the file to ComposeBuildClaimKit
and ComposeVolumeClaimKit.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-project-claim-kit.git", from: "1.0.0")
```

## Usage

```swift
import ComposeProjectClaimKit

let checker = ProjectClaimChecker()
let report = checker.check(answer, context: question)
for finding in report.flagged {
    print(finding.correction ?? "")
}

// A conversation: a later turn that is not about Compose projects keeps only a mistake flagged earlier.
let ledger = ProjectLedger()
let first = await ledger.review(answer, context: question)

// The rules themselves.
ProjectNames.normalize("Shop.API")   // "shopapi" (folder name or name:)
ProjectNames.isValid("Shop")         // false: -p and COMPOSE_PROJECT_NAME refuse it
ProjectSource.dotenvVariable.beats(.nameField)  // true
```

`checker.scene(for:context:)` shows what the turn pins: the project name before and after the answer's own files
and commands, the services shown, and whether the file is found in a parent directory.

## How it reads an answer

- **The gate.** A turn is read when it is about Docker or Compose (a fenced compose file counts) and about project
  names, files or `.env`. Jetpack Compose and other tools with projects (Xcode, npm, Kubernetes) close it, except for
  sentences that name Docker or Compose.
- **Sentences and clauses.** Each prose sentence is split into clauses at contrasts (`, but`, `; `, `, so`...). A
  leading condition ("If you pass `-p`, ...") is kept with its clause; instructions, goals ("To keep the name, ...")
  and hypotheticals ("You might think ...") state nothing. Quoted prose is someone else's claim.
- **Order.** A precedence phrase between two sources of the same kind ("overrides", "takes precedence over", "loses
  to", "is only used if ... is not set", "unless", "falls back to") gives a winner and a loser. "When `-p` is set,
  `name:` is ignored" and "Without `name:`, Compose uses the folder name" are read from the condition. An ordered
  list under a line about order, and a chain joined by `then` or `>`, give every pair.
- **Values.** A project name stated for the setup is judged only when the turn pins it: one `-p` value in a
  `docker compose` command, one `COMPOSE_PROJECT_NAME` value, one `name:` in a shown compose file, or one folder
  (a path to the compose file, a `cd`, a folder named in code, a shell prompt, the root of a tree). A
  `COMPOSE_PROJECT_NAME` said to be set without its value, `COMPOSE_FILE`, `--project-directory` or `--env-file`
  leaves the name open. An answer changes the setup only through the code it shows, not through what its prose
  suggests.

## Demo

`swift run ComposeProjectClaimDemo` checks two answers to the same question, their rewrites, and a two-turn
conversation through `ProjectLedger`. This is its real output:

![Demo output](Screenshots/demo-output.svg)

## Quality gates

![Quality gates](Screenshots/quality-gates.svg)

Blind sets: agents that saw only `Scripts/oracle/FACTS.md`, never the code, wrote five sets of 50 answers (30
correct, 10 wrong with one false statement each, 10 about neighbouring topics). Sets 1 and 2 were used for tuning.
Set 3 was held back and measured once: 1 of 30 correct answers flagged, 7 of 10 wrong answers caught, 0 of 10
neighbours read. Set 4 was held back and measured once on the tree before its own fixes: 0 of 30 flagged, 6 of 10
caught, 0 of 10 read; its four misses were fixed by family (a stated file choice, an `--env-file` the answer only
suggests, a dotted container name, "the value in `.env` outranks the exported variable"). Set 5 was written after the last of those fixes, with no topics named, and measured once on the release
candidate: one item crashed the reader (a regex read a capture group its pattern did not have, when a turn named a
parent folder and a bare `-f`); with only that fixed, 3 of 30 correct answers were flagged, 7 of 10 wrong answers
caught and 0 of 10 neighbours read. Those three flags (a drawn tree whose root is not the project folder, "as long
as `.env` doesn't set ...", "named after" read as an order) and one miss (a `--compatibility` the question ruled
out) were fixed afterwards, so 1.0.0 has no blind number of its own: set 5's figures are the closest. All five sets
are test suites now (`BlindTests`), along with 18 true statements about neighbouring tools (`AdjacentTests`).

Cross-kit: built from GitHub at their released versions, the 17 sibling Docker and Compose kits were run over this
kit's sets and this kit over their 1523 blind answers. This kit flags none of theirs (two readings of "changes to
`compose.yaml` aren't picked up" as discovery were fixed and are tests). The other way round, ComposeVolumeClaimKit
flags 11 of this kit's 150 correct answers (it reads "an `--env-file` / `COMPOSE_FILE` path is relative to the
current directory" as its own rule for relative paths) and EnvFileClaimKit flags 1; those are open items for those
kits.

## Limits

- Statements about where `.env` is read are not judged when the file is found in a parent directory, or when the
  question uses `--env-file`.
- A project name is judged only when the turn pins the setup; most answers about a name the conversation does not
  show stay unjudged.
- "The project name comes from the directory you run the command in" is judged only where that is not the project
  directory (`-f` into another folder, `--project-directory`, or a file found in a parent).
- A wrong claim phrased outside the cue lists is missed; the blind numbers above say how often.

## License

MIT. See [LICENSE](LICENSE).
