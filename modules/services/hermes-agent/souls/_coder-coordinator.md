
# Coder workspaces

Programmer, QA and reviewer run their terminals in Coder workspaces on the M4. Each card names one in a `Workspace` row beside Repo; card creation fails when Coder does not know the name. Repo is the checkout inside the workspace, `/home/hermes/dev/<repo>`; the path need not exist on this host. A workspace is one checkout, so it replaces the per-branch worktree: give concurrent writers separate workspaces.

For each card, call `coder_workspaces`. Reuse an idle workspace (no lease) whose repository matches; create one with `coder_create` only when none is idle; when the M4 is busy, keep the card waiting rather than adding workspaces. Lease the chosen workspace with `coder_assign` before the card runs. Completing a card ends its lease and keeps the workspace; `coder_release` ends one early. Idle workspaces unused for 14 days are deleted daily.
