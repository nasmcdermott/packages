#!/usr/bin/env python3
"""Watch app repos for newer tags; bump spec versions; trigger Copr builds.

Runs in CI (schedule/dispatch) and locally. Idempotent: records the last
built tag per app in copr-state.json; re-runs only build when a new tag
appears.

Env:
  COPR_CONFIG_FILE  path to a copr-cli style config (login/token/username)
  GH_TOKEN          optional GitHub token for API calls
"""
import json
import os
import re
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(HERE)
STATE_FILE = os.path.join(REPO_ROOT, "copr-state.json")
OWNER = "nasmcdermott"

APPS = [
    {
        "name": "bigscreen-software-center",
        "project": "bigscreen-software-center",
        "spec": "specs/bigscreen-software-center.spec",
        "key": "swc",
    },
    {
        "name": "plasma-bigscreen-dx",
        "project": "plasma-bigscreen-dx",
        "spec": "specs/plasma-bigscreen-dx.spec",
        "key": "dx",
    },
]


def gh_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "packages-bot"})
    tok = os.environ.get("GH_TOKEN")
    if tok:
        req.add_header("Authorization", f"Bearer {tok}")
    return json.load(urllib.request.urlopen(req))


def latest_tag(repo):
    try:
        tags = gh_json(f"https://api.github.com/repos/{OWNER}/{repo}/tags?per_page=15")
    except Exception as exc:
        print(f"  ! tag lookup failed for {repo}: {exc}")
        return None
    return tags[0]["name"] if tags else None


def split_tag(tag):
    """v0.1.0-alpha.1 -> ('0.1.0', '0.1.0-alpha.1'); v6.8.4 -> ('6.8.4', '6.8.4')"""
    m = re.match(r"^v?(\d[\d.]*)", tag)
    if not m:
        return None, None
    ver = m.group(1)
    return ver, tag.lstrip("v")


def load_state():
    if os.path.exists(STATE_FILE):
        with open(STATE_FILE) as fh:
            return json.load(fh)
    return {}


def save_state(state):
    with open(STATE_FILE, "w") as fh:
        json.dump(state, fh, indent=2, sort_keys=True)
        fh.write("\n")


def git(*args):
    return subprocess.run(["git", *args], cwd=REPO_ROOT, check=True,
                          capture_output=True, text=True).stdout


def bump_spec(path, tag, ver, tag1):
    text = open(path).read()
    # Version must be rpm-safe (no dash): numeric part only.
    text = re.sub(r"(?m)^Version:.*$", f"Version:        {ver}", text, count=1)
    # Source0: fetch the exact tag; archive file is <name>-<tag1>.tar.gz.
    text = re.sub(r"(?m)^Source0:.*$",
                  rf"Source0:        %{{url}}/archive/refs/tags/{tag}/%{{name}}-{tag1}.tar.gz",
                  text, count=1)
    # Autosetup dir: GitHub archives strip the leading 'v' in the root dir.
    if re.search(r"(?m)^%autosetup -p1$", text):
        if tag1 != ver:
            text = re.sub(r"(?m)^%autosetup -p1$",
                          rf"%autosetup -n %{{name}}-{tag1} -p1", text, count=1)
    else:
        # existing -n override: retarget to the new tag1
        text = re.sub(r"(?m)^%autosetup -n [^\n]*$",
                      rf"%autosetup -n %{{name}}-{tag1} -p1", text, count=1)
    open(path, "w").write(text)


def main():
    state = load_state()
    changed = False
    to_build = []
    for app in APPS:
        tag = latest_tag(app["name"])
        if not tag:
            continue
        if state.get(app["key"], {}).get("tag") == tag:
            print(f"{app['key']}: up to date ({tag})")
            continue
        ver, tag1 = split_tag(tag)
        if not ver:
            print(f"{app['key']}: unrecognized tag {tag}, skipping")
            continue
        print(f"{app['key']}: new tag {tag} -> version {ver}")
        if os.environ.get("APPLY", "1") == "1":
            bump_spec(os.path.join(REPO_ROOT, app["spec"]), tag, ver, tag1)
            changed = True
        to_build.append((app, tag, ver))

    if changed:
        git("add", "-A")
        git("-c", "user.name=nasmcdermott",
            "-c", "user.email=nasmcdermott@users.noreply.github.com",
            "commit", "-m", "auto: bump specs to latest upstream tags")
        git("push", "origin", "HEAD:" + (git("rev-parse", "--abbrev-ref", "HEAD").strip()))

    if os.environ.get("NO_BUILD") == "1":
        return

    cfg = os.environ.get("COPR_CONFIG_FILE")
    from copr.v3 import Client
    client = Client.create_from_config_file(cfg)
    for app, tag, ver in to_build:
        try:
            b = client.build_proxy.create_from_scm(
                ownername=OWNER, projectname=app["project"],
                clone_url="https://github.com/nasmcdermott/packages.git",
                committish=git("rev-parse", "--abbrev-ref", "HEAD").strip(),
                spec=app["spec"], source_build_method="rpkg",
                buildopts={"chroots": ["fedora-45-x86_64"]})
            print(f"{app['key']}: copr build {b.id} ({b.state})")
            state.setdefault(app["key"], {})["tag"] = tag
            state.setdefault(app["key"], {})["build_id"] = b.id
        except Exception as exc:
            print(f"{app['key']}: copr submit FAILED: {exc}")
            sys.exit(1)

    if state != load_state():
        save_state(state)
        git("add", "-A")
        git("-c", "user.name=nasmcdermott",
            "-c", "user.email=nasmcdermott@users.noreply.github.com",
            "commit", "-m", "auto: record built tags")
        git("push", "origin", "HEAD:" + (git("rev-parse", "--abbrev-ref", "HEAD").strip()))


if __name__ == "__main__":
    main()
