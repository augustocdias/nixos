

# Appended on hosts whose work roles run in Coder workspaces. A card's checkout lives in its workspace, which
# mirrors this host's home layout, so a path under ~/dev need not exist here; the coder plugin checks the
# Workspace row. An existing local path keeps the original check (extra repos, symlink escapes).
_local_inside_dev = _inside_dev


def _inside_dev(path):
    text = str(path or "").strip()
    if not text.startswith("/") or os.path.lexists(text):
        return _local_inside_dev(path)
    resolved = Path(text).resolve()
    if Path(SETTINGS["dev"]).resolve() in resolved.parents:
        return resolved
    return None
