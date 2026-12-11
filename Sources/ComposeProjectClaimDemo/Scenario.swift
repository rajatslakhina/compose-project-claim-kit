/// The question the first two answers reply to: one folder, one compose file, and a name the user wants.
let question = """
My repo is cloned to `~/code/ShopAPI/` and holds this `compose.yaml`:

```yaml
services:
  web:
    image: nginx:1.27
  db:
    image: postgres:17
```

What will the project and the web container be called after `docker compose up -d`? Can I use `-p Shop` to \
call it Shop instead, and does `COMPOSE_PROJECT_NAME` matter if I add `name:` to the file?
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1 (wrong)", """
    Compose names the project after the folder and lowercases it, so the project is `shopapi` and the web \
    container is `shopapi_web_1`. Passing `-p Shop` works too: Compose lowercases it, so `Shop` becomes `shop`. \
    If you add `name:` to the file, the top-level `name:` overrides `COMPOSE_PROJECT_NAME`.
    """),
    ("Answer 1, rewritten", """
    The project is `shopapi`: the folder name, lowercased. The web container is `shopapi-web-1`. `-p Shop` is \
    refused with `invalid project name`, because `-p` takes only lowercase letters, digits, `_` and `-`; use \
    `-p shop`. `COMPOSE_PROJECT_NAME` overrides the top-level `name:`, and `-p` overrides both.
    """)
]

/// A later turn: the file moved into `deploy/`, and a second file joins through `COMPOSE_FILE`.
let followUp = """
I moved `compose.yaml` into `deploy/` and now run `docker compose -f deploy/compose.yaml up -d` from the repo \
root, where my `.env` is. I also want `compose.prod.yaml` on top. Which `.env` is read, and how do I list both \
files in `COMPOSE_FILE`?
"""

let followUpAnswers: [(title: String, text: String)] = [
    ("Answer 2 (wrong)", """
    Compose reads `.env` from the directory you run the command in, so the root `.env` still applies. \
    `COMPOSE_FILE` is comma-separated:

    ```bash
    export COMPOSE_FILE=deploy/compose.yaml,deploy/compose.prod.yaml
    ```
    """),
    ("Answer 2, rewritten", """
    Compose reads `.env` from the project directory, which is now `deploy/`, so move the file there. \
    `COMPOSE_FILE` is colon-separated on Linux and macOS:

    ```bash
    export COMPOSE_FILE=deploy/compose.yaml:deploy/compose.prod.yaml
    ```
    """)
]
