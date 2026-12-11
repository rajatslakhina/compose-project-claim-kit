/// The sentences the kit writes for a wrong claim.
enum Wording {
    static let order = "Compose takes the project name from `-p`, then `COMPOSE_PROJECT_NAME` in the shell, then "
        + "`COMPOSE_PROJECT_NAME` in `.env`, then the top-level `name:`, then the project directory's name."
    static let fileOrder = "`-f` wins over `COMPOSE_FILE`, which wins over the default names; among those, Compose "
        + "uses `compose.yaml`, then `compose.yml`, then `docker-compose.yml`, then `docker-compose.yaml`."

    static func fact(_ fact: ProjectFact) -> String {
        switch fact {
        case .lastNameFieldWins:
            "With several `-f` files, the last file that sets `name:` wins."
        case .sameFolderNameShares:
            "Two folders with the same name get the same project name, so they share containers, networks and "
                + "volumes unless one sets another name (`-p`, `COMPOSE_PROJECT_NAME` or `name:`)."
        case .dotenvSetsProjectName:
            "`COMPOSE_PROJECT_NAME` in the project's `.env` sets the project name."
        case .nameFieldSubstitution:
            "`name:` takes `${VAR}` substitution like the rest of the file, `.env` included."
        case .leadingDigitAllowed:
            "A project name may start with a letter or a digit: `-p 2024q4` is accepted."
        case .nameFromWorkingDirectory:
            "The default project name is the project directory's name: the folder that holds the compose file (or "
                + "`--project-directory`), not the folder you run the command in."
        case .hyphenatedContainerNames:
            "Compose v2 names containers `<project>-<service>-<number>`, with hyphens; underscores were Compose v1."
        default:
            fileFact(fact)
        }
    }

    /// The facts about files and `.env`.
    static func fileFact(_ fact: ProjectFact) -> String {
        switch fact {
        case .defaultFilesMerged, .defaultFilesError, .defaultFilesWarn:
            "With several default file names in one folder, Compose uses one (`compose.yaml` first) and prints a "
                + "warning; it neither merges them nor fails."
        case .parentSearch:
            "With no compose file in the current directory, Compose looks in the parent directories and uses the "
                + "nearest one; that folder is the project directory."
        case .dotenvFromProjectDirectory:
            "Compose reads `.env` from the project directory (the compose file's folder, or `--project-directory`), "
                + "not from the directory you run the command in."
        case .projectDirectoryFlagMoves:
            "`--project-directory` moves the project directory: `.env` is read from there and the default project "
                + "name is that folder's name."
        case .envFileReplacesDotenv:
            "`--env-file` replaces the project `.env`; the default `.env` is not read as well."
        case .envFileRelativeToWorkingDirectory:
            "An `--env-file` path is relative to the directory you run the command in, not to the compose file."
        case .envFileRepeatable:
            "`--env-file` can be given more than once; every file is read."
        default:
            "`COMPOSE_FILE` can be set in `.env` as well as in the shell."
        }
    }

    static func precedence(winner: ProjectSource, loser: ProjectSource) -> String {
        winner.kind == .name ? order : fileOrder
    }

    static func validation(_ source: ProjectSource) -> String {
        source.refusesInvalidNames == true
            ? "`-p` and `COMPOSE_PROJECT_NAME` are not normalised: a value with uppercase letters, dots, spaces or "
                + "other characters stops the command with `invalid project name`. Only the folder name and `name:` "
                + "are lowercased and cleaned."
            : "The folder name and `name:` are normalised silently: lowercased, with every character other than "
                + "`a-z`, `0-9`, `_` and `-` dropped. Only `-p` and `COMPOSE_PROJECT_NAME` refuse such a name."
    }

    static func refusal(_ value: String, source: ProjectSource, refused: Bool) -> String {
        guard refused else {
            return source.refusesInvalidNames == true
                ? "`\(value)` is a valid project name (lowercase letters, digits, `_` and `-`, starting with a letter "
                    + "or a digit), so it is accepted as it is."
                : "Compose does not refuse a folder name or `name:`: it lowercases it and drops other characters "
                    + "(`\(value)` gives `\(ProjectNames.normalize(value) ?? value)`)."
        }
        return "`\(value)` is refused: `-p` and `COMPOSE_PROJECT_NAME` take only lowercase letters, digits, `_` and "
            + "`-`, starting with a letter or a digit, and stop with `invalid project name` otherwise."
    }

    static func discovery(_ file: String) -> String {
        "Without `-f`, Compose finds `compose.yaml`, `compose.yml`, `docker-compose.yml` and `docker-compose.yaml`; "
            + "any other name (`\(file)` here) needs `-f` or `COMPOSE_FILE`."
    }

    static let separator = "On Linux and macOS, `COMPOSE_FILE` separates files with `:` (`a.yaml:b.yaml`); `,` and `;` "
        + "are not separators there unless `COMPOSE_PATH_SEPARATOR` says so."

    static func projectName(_ actual: String?) -> String {
        guard let actual else {
            return "This setup gives no project at all: `-p` and `COMPOSE_PROJECT_NAME` refuse a value that is not "
                + "already a valid project name, so the command stops with `invalid project name`."
        }
        return "For the setup shown, the project name is `\(actual)`."
    }

    static func containerName(_ actual: String) -> String {
        "Compose v2 names this container `\(actual)`: `<project>-<service>-<number>`, with hyphens."
    }

    static func composeFileValue(_ value: String) -> String {
        "`COMPOSE_FILE=\(value)` names one file called `\(value)` on Linux and macOS: separate the files with `:`."
    }
}
