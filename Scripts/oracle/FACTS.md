# How Docker Compose finds and names a project (measured)

Measured on Docker Compose 2.32.4 (Engine 27.4.0, macOS host, colima), 2026-12-11, with `docker compose ...
config --format json` in a clean environment (only `HOME`, `PATH`, `DOCKER_HOST` set). `project.py` (101 cases)
and `extra.py` (6 cases) hold the scripts; `project.json` and `extra.json` the raw results. Only the container-name
case touched the daemon (`create`, then `down`).

Scope: the project **name**, which **compose file** is found, the **project directory**, where **`.env`** is read
from, `--env-file`, `COMPOSE_FILE`, and container names. Not here: how several `-f` files merge and override files
(ComposeMergeClaimKit), env-file line syntax (EnvFileClaimKit), relative paths inside the file (ComposeBuildClaimKit,
ComposeVolumeClaimKit), network and volume names (ComposeNetworkClaimKit, ComposeVolumeClaimKit).

Version and platform: these are Compose v2 (`docker compose`) on Linux/macOS. The old Python `docker-compose` v1,
`--compatibility`, Windows (where `COMPOSE_FILE` uses `;`), `docker stack deploy` and podman-compose behave
differently in places and are not judged.

## Project name

Where it comes from, highest first. Each pair was measured with both sources set to different names, and all five
at once:

1. `-p NAME` / `--project-name NAME`
2. `COMPOSE_PROJECT_NAME` in the shell environment
3. `COMPOSE_PROJECT_NAME` in the project's `.env`
4. top-level `name:` in the compose file (with several `-f` files, the **last** file that sets `name:` wins)
5. the project directory's name (the folder holding the first compose file, or `--project-directory`)

- An empty `COMPOSE_PROJECT_NAME=` (shell or `.env`) or `name: ""` is skipped: the next source decides.
- `name:` takes `${VAR}` substitution, including from `.env` (`name: ${STACK}-dev` with `STACK=shop` gives `shop-dev`).
- **Normalised silently:** the directory name and `name:` are lowercased and every character other than `a-z`,
  `0-9`, `_` and `-` is dropped, as are leading `_` and `-`: folder `My.App` gives `myapp`, `Zq_App!!` gives
  `zq_app`, `_lead` gives `lead`, an accented letter is dropped. No error.
- **Refused:** `-p`, shell `COMPOSE_PROJECT_NAME` and `.env` `COMPOSE_PROJECT_NAME` are **not** normalised. Any
  uppercase letter, dot, space, other character, or a leading `_`/`-` stops the command (exit 15): `invalid project
  name "MyApp": must consist only of lowercase alphanumeric characters, hyphens, and underscores as well as start
  with a letter or number`. A leading digit is fine (`9app`).
- Two folders with the same name (`a/web` and `b/web`) get the same project name, so they share containers,
  networks and volumes unless one sets another name.
- With `-f -` (file on stdin) the project directory is the current directory.

## Which compose file is found (no `-f`, no `COMPOSE_FILE`)

- Default names: `compose.yaml`, `compose.yml`, `docker-compose.yml`, `docker-compose.yaml`. Any other name
  (`stack.yaml`, `app.yml`) is not found: `no configuration file provided: not found` (exit 14).
- With more than one in the same folder, Compose uses **one** in this order: `compose.yaml`, `compose.yml`,
  `docker-compose.yml`, `docker-compose.yaml`, and prints a warning (`Found multiple config files with supported
  names: ...`, `Using ...`). It does not merge them and does not fail. (`docker-compose.yml` beats
  `docker-compose.yaml`.)
- **Parent directories:** with no compose file in the current directory, Compose walks up and uses the nearest
  folder above that has one. The project directory, and so the default project name, is that folder, not the
  current one.

## Project directory and `.env`

- The project directory is the folder of the first compose file (`-f sub/compose.yaml` from the parent: project
  `sub`), or `--project-directory DIR`. `--project-directory` also makes Compose look for the default file names in
  `DIR` (and above it).
- `.env` is read from the **project directory**: with `-f sub/compose.yaml` run from the parent, `sub/.env` is read
  and the parent's `.env` is not, even when `sub/` has none. With `--project-directory pd`, `pd/.env` is read.
- Exception, measured: when the file was found in a **parent** directory, a `.env` in the current directory is read
  if there is one (its values and its `COMPOSE_PROJECT_NAME`); with none there, the project directory's `.env` is.
- `--env-file FILE` **replaces** the project `.env` (keys only in `.env` are unset, its `COMPOSE_PROJECT_NAME` is
  ignored; a `COMPOSE_PROJECT_NAME` in FILE is used). The path is relative to the **current** directory, not the
  compose file. It can be given more than once (all read). A missing file is an error (`Couldn't find env file`,
  exit 15).

## `COMPOSE_FILE`

- A list of compose files, separated by `:` on Linux and macOS (`COMPOSE_FILE=a.yaml:b.yaml` reads both). `;` and `,`
  are not separators there (`stat a.yaml;b.yaml: no such file`), unless `COMPOSE_PATH_SEPARATOR` says so.
- It can be set in `.env` as well as the shell.
- `-f` wins over it: with `-f compose.yaml`, `COMPOSE_FILE` is ignored.
- Its paths are relative to the current directory; the project directory is the first file's folder.

## Container names

- Compose v2 names containers `<project>-<service>-<number>` with hyphens: `nameszq1211-web-1`, `nameszq1211-web-2`
  (`--scale web=2`). The underscore form `<project>_<service>_1` is Compose v1 (and `--compatibility`).
  The default network is `<project>_default`.
