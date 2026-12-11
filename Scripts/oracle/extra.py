#!/usr/bin/env python3
"""Follow-up measurements to project.py: `.env` under parent discovery when only the project root has one, the
name sources under --env-file, and the names `docker compose create` gives containers (the only case that touches
the daemon; it uses a run-unique project name and removes what it made)."""
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import project  # noqa: E402

TOKEN = project.TOKEN


def main():
    project.RESULTS.clear()
    os.makedirs(project.WORK, exist_ok=True)
    project.run("parent:env-root-only", {f"root{TOKEN}/compose.yaml": project.compose_file("web"),
                                         f"root{TOKEN}/.env": "X=project\n", f"root{TOKEN}/sub": None},
                cwd=f"root{TOKEN}/sub")
    project.run("parent:dotenv-name", {f"root{TOKEN}/compose.yaml": project.compose_file("web"),
                                       f"root{TOKEN}/sub/.env": f"COMPOSE_PROJECT_NAME=fromcwd{TOKEN}\n"},
                cwd=f"root{TOKEN}/sub")
    project.run("envfile:name", {f"{TOKEN}n/compose.yaml": project.compose_file("web"),
                                 f"{TOKEN}n/.env": f"COMPOSE_PROJECT_NAME=dotenv{TOKEN}\n",
                                 f"{TOKEN}n/other.env": "X=1\n"}, cwd=f"{TOKEN}n", args=["--env-file", "other.env"])
    project.run("envfile:name-inside", {f"{TOKEN}n/compose.yaml": project.compose_file("web"),
                                        f"{TOKEN}n/other.env": f"COMPOSE_PROJECT_NAME=other{TOKEN}\n"},
                cwd=f"{TOKEN}n", args=["--env-file", "other.env"])
    project.run("field:uppercase-variable", {f"{TOKEN}u/compose.yaml": project.compose_file("web", name="${S}"),
                                             f"{TOKEN}u/.env": "S=My.Shop\n"}, cwd=f"{TOKEN}u")
    # Container names: create, list by the project label, remove.
    name = f"names{TOKEN}"
    root = project.build({f"{TOKEN}c/compose.yaml": "services:\n  web:\n    image: alpine:3.20\n"
                                                    "    command: [\"true\"]\n"})
    where = os.path.join(root, f"{TOKEN}c")
    env = dict(project.ENV)
    create = subprocess.run(["docker", "compose", "-p", name, "create", "--scale", "web=2"], cwd=where, env=env,
                            capture_output=True, text=True)
    listed = subprocess.run(["docker", "ps", "-a", "--filter", f"label=com.docker.compose.project={name}",
                             "--format", "{{.Names}}"], env=env, capture_output=True, text=True)
    networks = subprocess.run(["docker", "network", "ls", "--filter", f"label=com.docker.compose.project={name}",
                               "--format", "{{.Name}}"], env=env, capture_output=True, text=True)
    down = subprocess.run(["docker", "compose", "-p", name, "down"], cwd=where, env=env, capture_output=True,
                          text=True)
    left = subprocess.run(["docker", "ps", "-a", "--filter", f"label=com.docker.compose.project={name}", "-q"],
                          env=env, capture_output=True, text=True)
    record = {"case": "containers:names", "project": name, "create_rc": create.returncode,
              "containers": sorted(listed.stdout.split()), "networks": sorted(networks.stdout.split()),
              "down_rc": down.returncode, "left": left.stdout.split()}
    project.RESULTS.append(record)
    print(record)
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "extra.json"), "w") as handle:
        json.dump(project.RESULTS, handle, indent=1, ensure_ascii=False)
    print(f"{len(project.RESULTS)} cases", file=sys.stderr)


if __name__ == "__main__":
    main()
