"""Coder workspaces as a Hermes terminal backend, the card leases that pick them, and their pruning.

A lease maps a card (or, outside a card, a session) to one workspace. A card's lease ends when the card is
done, archived or gone; a session's when it goes unused for SESSION_TTL. A workspace no lease holds and no
open card names is idle. `python coder.py prune` deletes idle workspaces Coder has not seen used for PRUNE_AFTER.
"""
import fcntl
import json
import os
import re
import secrets
import shlex
import shutil
import subprocess
import sys
import time
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path

SETTINGS = json.loads((Path(__file__).parent / "settings.json").read_text())
WORKSPACE_ROW = re.compile(r"^(?:\|\s*\**Workspace\**\s*\|\s*(.*?)\s*\|\s*|Workspace:[ \t]*(.*))$", re.M)
# limit: a session lease lapses after a week unused; tie it to session end if Hermes exposes one to plugins.
SESSION_TTL = 7 * 86400
PRUNE_AFTER = 14 * 86400
# The task id Hermes's prompt builder uses for its one-shot `uname` probe (agent/prompt_builder.py).
PROBE_TASK = "prompt-backend-probe"
FINISHED = {"done", "archived"}


def coder(*args, timeout=120):
    """Run the coder CLI (the Nix wrapper on PATH supplies URL and token) and return its stdout."""
    result = subprocess.run(["coder", *args], capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
    if result.returncode != 0:
        raise RuntimeError(f"coder {args[0]} failed: {(result.stderr or result.stdout).strip()}")
    return result.stdout


def workspaces():
    """Coder's workspaces by name."""
    return {ws["name"]: ws for ws in json.loads(coder("list", "-o", "json") or "[]")}


def _root():
    from hermes_constants import get_default_hermes_root

    return Path(get_default_hermes_root())


@contextmanager
def state():
    """The lease state, locked for the block and saved after it."""
    path = _root() / "coder" / "state.json"
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with open(path.with_suffix(".lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        data = json.loads(path.read_text()) if path.exists() else {}
        data.setdefault("leases", {})
        data.setdefault("workspaces", {})
        yield data
        temporary = path.with_name(f".{path.name}.{os.getpid()}")
        temporary.write_text(json.dumps(data, indent=2))
        temporary.replace(path)


def _board():
    from hermes_cli import kanban_db as kb
    from hermes_cli.kanban_db_connect import connect_closing

    return kb, connect_closing


def card_status(card):
    kb, connect = _board()
    with connect() as conn:
        task = kb.get_task(conn, card)
        return task.status if task else None


def card_workspace(card, depth=4):
    """The Workspace row of the card, else of the cards it waits on (nearest first)."""
    kb, connect = _board()
    with connect() as conn:
        frontier, seen = [card], {card}
        for _ in range(depth + 1):
            related = []
            for cid in frontier:
                task = kb.get_task(conn, cid)
                if task is None:
                    continue
                name = workspace_row(task.body)
                if name:
                    return name
                related += [pid for pid in kb.parent_ids(conn, cid) if pid not in seen]
            seen.update(related)
            frontier = related
    return ""


def workspace_row(body):
    match = WORKSPACE_ROW.search(body or "")
    return ((match.group(1) or match.group(2)).replace("`", "").strip()) if match else ""


def active_leases(data, now=None):
    """Drop ended leases from the state and return the rest."""
    now = time.time() if now is None else now
    for key, lease in list(data["leases"].items()):
        if lease["kind"] == "card":
            ended = card_status(key) in FINISHED | {None}
        else:
            ended = now - lease["at"] >= SESSION_TTL
        if ended:
            del data["leases"][key]
    return data["leases"]


def create(data, repo="", branch="", name=""):
    """Create a workspace from the template; a blank one has no repository."""
    name = name or f"hermes-{secrets.token_hex(4)}"
    args = ["create", name, "--template", SETTINGS["template"], "--use-parameter-defaults", "--yes"]
    for key, value in (("repo", repo), ("branch", branch)):
        if value:
            args += ["--parameter", f"{key}={value}"]
    coder(*args, timeout=1800)
    data["workspaces"][name] = {"repo": repo, "branch": branch}
    return name


def claims(data, now=None):
    """Workspace -> holder for every workspace that is not idle: active leases, and the Workspace rows of
    cards not yet done or archived (a ready card holds no lease until it runs)."""
    held = {}
    kb, connect = _board()
    with connect() as conn:
        for task in kb.list_tasks(conn):
            name = workspace_row(task.body)
            if name and task.status not in FINISHED:
                held.setdefault(name, task.id)
    for key, lease in active_leases(data, now).items():
        held[lease["workspace"]] = key
    return held


def _take_named(data, card, workspace, live):
    """Lease the workspace a card names: it must exist, and a running card must not hold it.
    A session lease on it gives way to the card."""
    if workspace not in live:
        raise RuntimeError(f"Card {card} names workspace {workspace}, which Coder does not have; fix its Workspace row")
    for other, lease in list(data["leases"].items()):
        if other == card or lease["workspace"] != workspace:
            continue
        if lease["kind"] == "session":
            del data["leases"][other]
        elif card_status(other) == "running":
            raise RuntimeError(f"Workspace {workspace} is in use by running card {other}; lease another with coder_assign")
    return workspace


def resolve(session):
    """The workspace for this terminal: the card's lease, the card's Workspace row, the session's lease,
    an idle workspace, or a new blank one. The choice is leased to the card or session."""
    card = os.environ.get("HERMES_KANBAN_TASK", "")
    key = card or session
    # limit: Coder calls (list, and create for up to 30 min) run under the state lock, so concurrent terminal
    # starts wait for each other; move them outside the lock if parallel cards stall.
    with state() as data:
        live = workspaces()
        chosen = active_leases(data).get(key, {}).get("workspace")
        named = card_workspace(card) if card and chosen not in live else ""
        if named:
            chosen = _take_named(data, card, named, live)
        if chosen not in live:
            busy = claims(data)
            idle = sorted((ws for name, ws in live.items() if name not in busy),
                          key=lambda ws: ws.get("last_used_at") or "", reverse=True)
            chosen = idle[0]["name"] if idle else create(data)
            live.setdefault(chosen, {"name": chosen})
        data["leases"][key] = {"workspace": chosen, "kind": "card" if card else "session", "at": time.time()}
    return chosen, live[chosen]


def _age(stamp, now):
    """Seconds since a Coder RFC 3339 timestamp (nanosecond precision is cut to microseconds)."""
    stamp = re.sub(r"(\.\d{6})\d+", r"\1", stamp.replace("Z", "+00:00"))
    return now - datetime.fromisoformat(stamp).timestamp()


# Every checkout and worktree under ~/dev: uncommitted changes, stashes, and commits on no remote.
UNSAVED_SCRIPT = r"""
for g in "$HOME"/dev/*/.git; do
  [ -e "$g" ] || continue
  d=${g%/.git}
  git -C "$d" worktree list --porcelain | sed -n 's/^worktree //p' | while read -r w; do
    [ -z "$(git -C "$w" status --porcelain)" ] || echo "$w: uncommitted changes"
  done
  [ -z "$(git -C "$d" stash list)" ] || echo "$d: stashed changes"
  [ -z "$(git -C "$d" log --branches --not --remotes --oneline -1)" ] || echo "$d: unpushed commits"
done
"""


def unsaved(name, ws):
    """What a workspace holds that no remote has; a stopped workspace is started for the check, then stopped."""
    stopped = (ws.get("latest_build") or {}).get("status") == "stopped"
    if stopped:
        coder("start", name, "--yes", timeout=1800)
    try:
        return coder("ssh", name, "--", UNSAVED_SCRIPT, timeout=600).split("\n")
    finally:
        if stopped:
            coder("stop", name, "--yes", timeout=1800)


def notify(text):
    """Send text to the home channel (/sethome) of every platform the root profile has one on."""
    from gateway.config import load_gateway_config
    from hermes_cli.send_cmd import _load_hermes_env

    _load_hermes_env()
    homes = [p.value for p, cfg in load_gateway_config().platforms.items() if cfg.home_channel and cfg.home_channel.chat_id]
    if not homes:
        print("no home channel set (/sethome); warning not sent", file=sys.stderr)
    for platform in homes:
        subprocess.run(["hermes", "send", "--quiet", "--to", platform, text], timeout=120, stdin=subprocess.DEVNULL)


def prune(now=None):
    """Delete every idle workspace (see claims) that Coder last saw used PRUNE_AFTER ago or more, unless it holds
    work no remote has or cannot be checked; those are kept and reported. A workspace never used reports Go's
    zero time and is kept."""
    now = time.time() if now is None else now
    deleted, kept = [], {}
    with state() as data:
        busy = claims(data, now)
        for name, ws in workspaces().items():
            used = ws.get("last_used_at") or ""
            if name in busy or not used or used.startswith("0001-") or _age(used, now) < PRUNE_AFTER:
                continue
            try:
                dirt = [line for line in unsaved(name, ws) if line.strip()]
            except Exception as e:
                dirt = [f"could not check: {e}"]
            if dirt:
                kept[name] = dirt
                continue
            coder("delete", name, "--yes", timeout=1800)
            data["workspaces"].pop(name, None)
            deleted.append(name)
    if kept:
        notify("\n".join(["⚠️ Coder workspaces kept from pruning, unsaved work:"]
                          + [f"- {name}: {'; '.join(dirt)}" for name, dirt in kept.items()]))
    return deleted, kept


# --- Terminal backend ---------------------------------------------------------------------------------------

def _git_setup(cwd):
    """Shell that creates the start directory and gives Git the agent identity, signing with the forwarded agent."""
    git = SETTINGS["git"]
    settings = {
        "user.name": git["name"],
        "user.email": git["email"],
        "user.signingKey": f"key::{git['signing_key']}",
        "gpg.format": "ssh",
        "commit.gpgSign": "true",
        "tag.gpgSign": "true",
        "core.sshCommand": "ssh -o UserKnownHostsFile=~/.ssh/github_known_hosts -o StrictHostKeyChecking=yes",
    }
    lines = [
        f"mkdir -p {shlex.quote(cwd)} ~/.ssh",
        f"printf '%s' {shlex.quote(SETTINGS['github_known_hosts'])} > ~/.ssh/github_known_hosts",
        *(f"git config --global {shlex.quote(key)} {shlex.quote(value)}" for key, value in settings.items()),
    ]
    return " && ".join(lines)


def environment_class():
    from tools.environments.ssh import SSHEnvironment

    class CoderEnvironment(SSHEnvironment):
        """Hermes's SSH environment, reached through `coder ssh --stdio`, with the Git agent forwarded."""

        def __init__(self, workspace, cwd, timeout, probe=False):
            self.workspace = workspace
            self._start_dir = cwd
            self._probe = probe
            super().__init__(host=f"coder.{workspace}", user=SETTINGS["user"], cwd=cwd, timeout=timeout, probe_only=probe)

        def _build_ssh_command(self, extra_args=None, send_env=()):
            command = super()._build_ssh_command(extra_args, send_env)
            # ssh keeps the first value of each option, so these go before Hermes's own.
            return [command[0],
                    "-o", f"ProxyCommand=coder ssh --stdio {shlex.quote(self.workspace)}",
                    # Coder authenticates the tunnel; the workspace's host key changes with every rebuild.
                    "-o", "UserKnownHostsFile=/dev/null",
                    "-o", "StrictHostKeyChecking=no",
                    "-o", "LogLevel=ERROR",
                    "-o", f"ForwardAgent={SETTINGS['agent_socket']}",
                    *command[1:]]

        def _establish_connection(self):
            super()._establish_connection()
            if self._probe:
                return
            result = self._run_ssh(_git_setup(self._start_dir), timeout=60)
            if result.returncode != 0:
                raise RuntimeError(f"Coder workspace {self.workspace} setup failed: {result.stderr.strip()}")

    return CoderEnvironment


def provider():
    from agent.terminal_env_provider import TerminalEnvironmentProvider

    class CoderProvider(TerminalEnvironmentProvider):
        is_remote = True
        # Not a container to Hermes: workspaces keep mac-hermes's /home/hermes layout, so host-looking
        # paths are real there and must not be rewritten.
        is_container = False

        @property
        def name(self):
            return "coder"

        @property
        def display_name(self):
            return "Coder workspace"

        @property
        def env_description(self):
            return "a Coder workspace (Linux container on the M4 macmini)"

        def is_available(self):
            return shutil.which("coder") is not None

        def create_environment(self, *, cwd, timeout, task_id="default", **_):
            if task_id == PROBE_TASK:
                live = sorted(workspaces().values(), key=lambda ws: ws.get("last_used_at") or "", reverse=True)
                if not live:
                    raise RuntimeError("Coder has no workspace to probe")
                return environment_class()(live[0]["name"], "~", timeout, probe=True)
            workspace, info = resolve(task_id)
            if (info.get("latest_build") or {}).get("status") == "stopped":
                coder("start", workspace, "--yes", timeout=1800)
            return environment_class()(workspace, cwd, timeout)

    return CoderProvider()


# --- Coordinator tools ----------------------------------------------------------------------------------------

def _json(value):
    return json.dumps(value, default=str)


def _tool(handler):
    def run(args, **_):
        try:
            return _json(handler(args or {}))
        except Exception as e:
            return _json({"error": str(e)})

    run.__name__ = handler.__name__
    run.__doc__ = handler.__doc__
    return run


@_tool
def coder_workspaces(args):
    """List Coder workspaces with their repository, status, last use and lease (card or session)."""
    with state() as data:
        leases = active_leases(data)
        holder = {lease["workspace"]: key for key, lease in leases.items()}
        return [{
            "name": name,
            "status": (ws.get("latest_build") or {}).get("status"),
            "last_used_at": ws.get("last_used_at"),
            **data["workspaces"].get(name, {"repo": "", "branch": ""}),
            "lease": holder.get(name),
        } for name, ws in workspaces().items()]


@_tool
def coder_create(args):
    """Create a workspace from the nix template that clones repo at branch."""
    repo = str(args.get("repo") or "").strip()
    if not repo:
        raise ValueError("repo is required")
    with state() as data:
        name = create(data, repo, str(args.get("branch") or "").strip(), str(args.get("name") or "").strip())
    return {"created": name}


@_tool
def coder_assign(args):
    """Lease a workspace to a card (or a session id), so its programmer, QA and reviewer terminals run there."""
    card = str(args.get("card") or "").strip()
    workspace = str(args.get("workspace") or "").strip()
    if not card or not workspace:
        raise ValueError("card and workspace are required")
    if workspace not in workspaces():
        raise ValueError(f"Coder has no workspace {workspace}")
    kind = "card" if card_status(card) is not None else "session"
    with state() as data:
        for key, lease in active_leases(data).items():
            if lease["workspace"] == workspace and key != card and lease["kind"] == "card":
                raise ValueError(f"{workspace} is leased to card {key}")
        data["leases"][card] = {"workspace": workspace, "kind": kind, "at": time.time()}
    return {"assigned": workspace, "to": card}


@_tool
def coder_release(args):
    """End a card's (or session's) workspace lease; the workspace stays for reuse."""
    card = str(args.get("card") or "").strip()
    with state() as data:
        lease = data["leases"].pop(card, None)
    return {"released": lease["workspace"] if lease else None, "card": card}


TOOLS = [
    (coder_workspaces, {}, []),
    (coder_create, {"repo": "Repository URL to clone", "branch": "Branch to check out (optional)",
                    "name": "Workspace name (optional)"}, ["repo"]),
    (coder_assign, {"card": "Card id, or a session id", "workspace": "Workspace name"}, ["card", "workspace"]),
    (coder_release, {"card": "Card id, or a session id"}, ["card"]),
]


def card_guard(tool_name=None, args=None, **_):
    """Card creation names a workspace Coder knows; work-role cards must name one unless a parent card does."""
    if tool_name != "kanban_create":
        return None
    args = args or {}
    name = workspace_row(args.get("body", ""))
    if not name:
        if args.get("assignee") in SETTINGS["profiles"] and not any(card_workspace(str(p)) for p in args.get("parents") or []):
            return {"action": "block", "message": "Add a Workspace row naming a Coder workspace (coder_workspaces lists them)"}
        return None
    try:
        known = workspaces()
    except Exception as e:
        return {"action": "block", "message": f"Cannot check the Workspace row: {e}"}
    if name not in known:
        return {"action": "block", "message": f"Coder has no workspace {name}; coder_workspaces lists them, coder_create makes one"}
    return None


if __name__ == "__main__" and sys.argv[1:] == ["prune"]:
    deleted, kept = prune()
    for name in deleted:
        print(f"deleted {name}")
    for name, dirt in kept.items():
        print(f"kept {name}: {'; '.join(dirt)}")
