#!/usr/bin/env python3
"""Measures how Docker Compose finds and names a project.

Every case builds a fresh tree under WORK, runs `docker compose ... config --format json` there with a clean
environment (only HOME, PATH and DOCKER_HOST), and records the exit code, the project name, the services (each
candidate compose file defines a differently named service, so the services show which files were read), the
values of `${X}`/`${Y}` (showing which `.env` was read) and the first stderr lines. `config` does not create
anything. Every directory name carries the run token `zq1211` so no case can meet another session's project.
"""
import json
import os
import shutil
import subprocess
import sys

TOKEN = "zq1211"
WORK = "/tmp/llmrun-2026-12-11/oracle/work"
ENV = {k: os.environ[k] for k in ("HOME", "PATH", "DOCKER_HOST") if k in os.environ}
RESULTS = []


def compose_file(service, name=None, extra=""):
    head = f"name: {json.dumps(name)}\n" if name is not None else ""
    return (head + "services:\n"
            f"  {service}:\n"
            "    image: alpine:3.20\n"
            "    environment:\n"
            "      X: ${X:-unset}\n"
            "      Y: ${Y:-unset}\n" + extra)


def build(tree):
    """tree: {relative path: text}; a value of None makes a directory."""
    root = os.path.join(WORK, f"case-{len(RESULTS):03d}")
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(root)
    for path, text in tree.items():
        full = os.path.join(root, path)
        if text is None:
            os.makedirs(full, exist_ok=True)
            continue
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as handle:
            handle.write(text)
    return root


def run(case, tree, cwd=".", args=(), env=None, stdin=None):
    root = build(tree)
    where = os.path.normpath(os.path.join(root, cwd))
    os.makedirs(where, exist_ok=True)
    command = ["docker", "compose", *args, "config", "--format", "json"]
    full_env = dict(ENV, **(env or {}))
    done = subprocess.run(command, cwd=where, env=full_env, capture_output=True, text=True, input=stdin)
    record = {"case": case, "tree": tree, "cwd": cwd, "args": list(args), "env": env or {}, "rc": done.returncode,
              "stderr": done.stderr.strip().splitlines()[:2]}
    if done.returncode == 0:
        data = json.loads(done.stdout)
        record["name"] = data.get("name")
        services = data.get("services", {})
        record["services"] = sorted(services)
        record["values"] = {s: {k: v.get("environment", {}).get(k) for k in ("X", "Y")}
                            for s, v in services.items()}
    RESULTS.append(record)
    shown = record.get("name"), record.get("services"), record.get("values")
    print(f"{case}: rc={done.returncode} {shown if done.returncode == 0 else record['stderr']}")
    return record


def names():
    """Each source of the name alone, with valid and invalid values."""
    samples = [f"{TOKEN}app", "Zq1211App", f"{TOKEN}.my app", f"{TOKEN}_x-y", f"_{TOKEN}lead", f"{TOKEN}!!!",
               f"{TOKEN}-Äö", f"9{TOKEN}", "-zq1211"]
    for sample in samples:
        run(f"dir:{sample}", {f"{sample}/compose.yaml": compose_file("web")}, cwd=sample)
    for sample in samples:
        run(f"p:{sample}", {f"{TOKEN}base/compose.yaml": compose_file("web")}, cwd=f"{TOKEN}base",
            args=["-p", sample])
        run(f"shell:{sample}", {f"{TOKEN}base/compose.yaml": compose_file("web")}, cwd=f"{TOKEN}base",
            env={"COMPOSE_PROJECT_NAME": sample})
        run(f"dotenv:{sample}", {f"{TOKEN}base/compose.yaml": compose_file("web"),
                                 f"{TOKEN}base/.env": f"COMPOSE_PROJECT_NAME={sample}\n"}, cwd=f"{TOKEN}base")
        run(f"field:{sample}", {f"{TOKEN}base/compose.yaml": compose_file("web", name=sample)}, cwd=f"{TOKEN}base")
    run("shell:empty", {f"{TOKEN}base/compose.yaml": compose_file("web")}, cwd=f"{TOKEN}base",
        env={"COMPOSE_PROJECT_NAME": ""})
    run("dotenv:empty", {f"{TOKEN}base/compose.yaml": compose_file("web"),
                         f"{TOKEN}base/.env": "COMPOSE_PROJECT_NAME=\n"}, cwd=f"{TOKEN}base")
    run("field:empty", {f"{TOKEN}base/compose.yaml": compose_file("web", name="")}, cwd=f"{TOKEN}base")
    run("field:variable", {f"{TOKEN}base/compose.yaml": compose_file("web", name="${STACK}-dev"),
                           f"{TOKEN}base/.env": "STACK=shop\n"}, cwd=f"{TOKEN}base")


def precedence():
    """Every pair of sources set to different valid names, and all five."""
    sources = ["p", "shell", "dotenv", "field", "dir"]

    def setup(chosen):
        directory = f"dir{TOKEN}"
        tree = {f"{directory}/compose.yaml": compose_file("web", name=f"field{TOKEN}" if "field" in chosen else None)}
        args, env = [], {}
        if "p" in chosen:
            args = ["-p", f"p{TOKEN}"]
        if "shell" in chosen:
            env["COMPOSE_PROJECT_NAME"] = f"shell{TOKEN}"
        if "dotenv" in chosen:
            tree[f"{directory}/.env"] = f"COMPOSE_PROJECT_NAME=dotenv{TOKEN}\n"
        return tree, directory, args, env

    for index, first in enumerate(sources):
        for second in sources[index + 1:]:
            tree, directory, args, env = setup({first, second})
            run(f"pair:{first}+{second}", tree, cwd=directory, args=args, env=env)
    tree, directory, args, env = setup(set(sources))
    run("pair:all", tree, cwd=directory, args=args, env=env)
    run("field:two-files", {f"{TOKEN}two/a.yaml": compose_file("web", name=f"first{TOKEN}"),
                            f"{TOKEN}two/b.yaml": f"name: second{TOKEN}\n"}, cwd=f"{TOKEN}two",
        args=["-f", "a.yaml", "-f", "b.yaml"])
    run("field:second-only", {f"{TOKEN}two/a.yaml": compose_file("web"),
                              f"{TOKEN}two/b.yaml": f"name: second{TOKEN}\n"}, cwd=f"{TOKEN}two",
        args=["-f", "a.yaml", "-f", "b.yaml"])
    run("dir:two-files", {f"{TOKEN}one/a.yaml": compose_file("web"),
                          f"{TOKEN}other/b.yaml": "services:\n  web:\n    image: alpine:3.21\n"},
        cwd=f"{TOKEN}one", args=["-f", "a.yaml", "-f", f"../{TOKEN}other/b.yaml"])
    run("dir:same-basename-a", {f"a{TOKEN}/web{TOKEN}/compose.yaml": compose_file("web")}, cwd=f"a{TOKEN}/web{TOKEN}")
    run("dir:same-basename-b", {f"b{TOKEN}/web{TOKEN}/compose.yaml": compose_file("api")}, cwd=f"b{TOKEN}/web{TOKEN}")


DEFAULTS = ["compose.yaml", "compose.yml", "docker-compose.yaml", "docker-compose.yml"]


def discovery():
    """Which file is found without -f, in the directory and above it."""
    service = {name: name.replace(".", "_").replace("-", "_") for name in DEFAULTS + ["stack.yaml"]}
    for name in DEFAULTS + ["stack.yaml"]:
        run(f"alone:{name}", {f"{TOKEN}d/{name}": compose_file(service[name])}, cwd=f"{TOKEN}d")
    for index, first in enumerate(DEFAULTS):
        for second in DEFAULTS[index + 1:]:
            run(f"both:{first}+{second}", {f"{TOKEN}d/{first}": compose_file(service[first]),
                                           f"{TOKEN}d/{second}": compose_file(service[second])}, cwd=f"{TOKEN}d")
    run("all-four", {f"{TOKEN}d/{n}": compose_file(service[n]) for n in DEFAULTS}, cwd=f"{TOKEN}d")
    run("parent:one-up", {f"root{TOKEN}/compose.yaml": compose_file("web"), f"root{TOKEN}/sub": None},
        cwd=f"root{TOKEN}/sub")
    run("parent:three-up", {f"root{TOKEN}/compose.yaml": compose_file("web"), f"root{TOKEN}/a/b/c": None},
        cwd=f"root{TOKEN}/a/b/c")
    run("parent:env", {f"root{TOKEN}/compose.yaml": compose_file("web"), f"root{TOKEN}/.env": "X=project\n",
                       f"root{TOKEN}/sub/.env": "X=cwd\nY=cwd\n"}, cwd=f"root{TOKEN}/sub")
    run("parent:nearest", {f"root{TOKEN}/compose.yaml": compose_file("outer"),
                           f"root{TOKEN}/mid/docker-compose.yml": compose_file("inner"),
                           f"root{TOKEN}/mid/sub": None}, cwd=f"root{TOKEN}/mid/sub")
    run("parent:override-only-here", {f"root{TOKEN}/compose.yaml": compose_file("web"),
                                      f"root{TOKEN}/sub/compose.override.yaml": "services:\n  extra:\n"
                                                                              "    image: alpine:3.20\n"},
        cwd=f"root{TOKEN}/sub")


def directories():
    """Where `.env` is read from, and the project directory, for -f, --project-directory and --env-file."""
    tree = {f"top{TOKEN}/.env": "X=cwd\n", f"top{TOKEN}/sub{TOKEN}/compose.yaml": compose_file("web"),
            f"top{TOKEN}/sub{TOKEN}/.env": "X=filedir\n"}
    run("f:sub-from-parent", tree, cwd=f"top{TOKEN}", args=["-f", f"sub{TOKEN}/compose.yaml"])
    tree2 = {f"top{TOKEN}/.env": "X=cwd\nY=cwd\n", f"top{TOKEN}/sub{TOKEN}/compose.yaml": compose_file("web")}
    run("f:sub-no-env-there", tree2, cwd=f"top{TOKEN}", args=["-f", f"sub{TOKEN}/compose.yaml"])
    tree3 = {f"top{TOKEN}/compose.yaml": compose_file("web"), f"top{TOKEN}/.env": "X=filedir\n",
             f"top{TOKEN}/pd{TOKEN}/.env": "X=projectdir\n"}
    run("pd:with-default-file", tree3, cwd=f"top{TOKEN}", args=["--project-directory", f"pd{TOKEN}"])
    run("pd:with-f", tree3, cwd=f"top{TOKEN}", args=["-f", "compose.yaml", "--project-directory", f"pd{TOKEN}"])
    tree4 = {f"top{TOKEN}/pd{TOKEN}/compose.yaml": compose_file("web"), f"top{TOKEN}/pd{TOKEN}/.env": "X=pd\n"}
    run("pd:finds-file-there", tree4, cwd=f"top{TOKEN}", args=["--project-directory", f"pd{TOKEN}"])
    tree5 = {f"e{TOKEN}/compose.yaml": compose_file("web"), f"e{TOKEN}/.env": "X=dotenv\nY=dotenv\n",
             f"e{TOKEN}/custom.env": "X=custom\n"}
    run("envfile:replaces", tree5, cwd=f"e{TOKEN}", args=["--env-file", "custom.env"])
    run("envfile:twice", dict(tree5, **{f"e{TOKEN}/more.env": "Y=more\n"}), cwd=f"e{TOKEN}",
        args=["--env-file", "custom.env", "--env-file", "more.env"])
    run("envfile:missing", tree5, cwd=f"e{TOKEN}", args=["--env-file", "nope.env"])
    run("envfile:relative-to-cwd", {f"e{TOKEN}/sub/compose.yaml": compose_file("web"),
                                    f"e{TOKEN}/custom.env": "X=cwdrelative\n",
                                    f"e{TOKEN}/sub/custom.env": "X=filerelative\n"},
        cwd=f"e{TOKEN}", args=["-f", "sub/compose.yaml", "--env-file", "custom.env"])
    run("stdin", {f"s{TOKEN}/.env": "X=cwd\n"}, cwd=f"s{TOKEN}", args=["-f", "-"], stdin=compose_file("web"))


def compose_file_variable():
    """COMPOSE_FILE: separators, `.env`, against -f."""
    tree = {f"c{TOKEN}/a.yaml": compose_file("alpha"),
            f"c{TOKEN}/b.yaml": "services:\n  beta:\n    image: alpine:3.20\n",
            f"c{TOKEN}/compose.yaml": compose_file("plain")}
    run("cf:colon", tree, cwd=f"c{TOKEN}", env={"COMPOSE_FILE": "a.yaml:b.yaml"})
    run("cf:semicolon", tree, cwd=f"c{TOKEN}", env={"COMPOSE_FILE": "a.yaml;b.yaml"})
    run("cf:comma", tree, cwd=f"c{TOKEN}", env={"COMPOSE_FILE": "a.yaml,b.yaml"})
    run("cf:separator-semicolon", tree, cwd=f"c{TOKEN}",
        env={"COMPOSE_FILE": "a.yaml;b.yaml", "COMPOSE_PATH_SEPARATOR": ";"})
    run("cf:dotenv", dict(tree, **{f"c{TOKEN}/.env": "COMPOSE_FILE=a.yaml:b.yaml\n"}), cwd=f"c{TOKEN}")
    run("cf:against-f", tree, cwd=f"c{TOKEN}", args=["-f", "compose.yaml"], env={"COMPOSE_FILE": "a.yaml:b.yaml"})
    run("cf:single", tree, cwd=f"c{TOKEN}", env={"COMPOSE_FILE": "a.yaml"})
    run("cf:subdir-relative", {f"c{TOKEN}/conf/a.yaml": compose_file("alpha"), f"c{TOKEN}/run": None},
        cwd=f"c{TOKEN}/run", env={"COMPOSE_FILE": "../conf/a.yaml"})
    run("cf:name-from-file-dir", {f"c{TOKEN}/conf{TOKEN}/a.yaml": compose_file("alpha")}, cwd=f"c{TOKEN}",
        env={"COMPOSE_FILE": f"conf{TOKEN}/a.yaml"})


def main():
    shutil.rmtree(WORK, ignore_errors=True)
    os.makedirs(WORK)
    for part in (names, precedence, discovery, directories, compose_file_variable):
        part()
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "project.json"), "w") as handle:
        json.dump(RESULTS, handle, indent=1, ensure_ascii=False)
    print(f"{len(RESULTS)} cases", file=sys.stderr)


if __name__ == "__main__":
    main()
