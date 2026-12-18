---
name: setup-dev-skills
description: "Configure shared development skills: discover the project's tracker, triage vocabulary, domain documents, and standards; initialize a .dev-artifacts workspace, local-only or partly versioned."
disable-model-invocation: true
---

# Setup development skills

Read [Shared workflow](WORKFLOW.md) first. This is a prompt-driven discovery and configuration conversation, not a runtime service or configuration parser. Explore, present evidence, resolve material choices, then write. Preserve existing user decisions on every rerun.

## 1. Explore the invocation directory

Retain its absolute path. This skill initializes exactly `<invocation-directory>/.dev-artifacts/`, even when invoked in a repository subdirectory. Detect whether the directory is in a non-bare Git working tree. Read relevant already supplied project instructions; discover authoritative glossary, ADR, and standards references without guessing or rewriting context files.

Inspect existing workspace files, Git remotes, available tracker connections, project metadata, and real labels/statuses. Monorepo signals include package workspaces and genuinely separate packages with their own source. Default to a single domain context unless evidence requires several.

Before any artifact writes:

1. Refuse a workspace/target symlink escape. Do not overwrite or migrate an unrelated directory.
2. In Git, list tracked files under the target `.dev-artifacts/`. A tracked `.dev-artifacts/.gitignore` marks a versioned workspace (section F); every tracked file must be one it re-includes. Any other tracked file is a conflict: stop, because ignore rules cannot untrack it. Never run `git rm --cached` automatically.
3. Resolve the exclusion file with `git rev-parse --path-format=absolute --git-path info/exclude`. Do not assume `.git` is a directory. This also supports a separate-git-dir checkout and a human-provided linked checkout.
4. If the exclusion file is inaccessible, report its exact path and missing permission. Do not claim safe exclusion or silently continue writing unexcluded artifacts.

Write the ignore rules for the versioning mode chosen in section F before any other artifact. Outside Git, initialization may proceed local-only, but explicitly report that Git exclusion is unavailable. A rerun after `git init` must complete exclusion.

## 2. Present findings and resolve configuration

Summarize what exists and what is missing. Lead each material choice with a recommendation. Use the harness's question UI, batching independent decisions when useful. Skip questions already settled by evidence or prior configuration. Do not ask users for identifiers tools can discover.

### A. Issue tracker

Use existing tracker configuration first. A GitHub remote suggests GitHub; a GitLab remote suggests GitLab. Local Markdown works without remote access or mutations. Linear uses the connected MCP and the custom-tracker path below. Ask only when tracker/project selection is genuinely ambiguous.

- GitHub: adapt [issue-tracker-github.md](issue-tracker-github.md) with the actual repository.
- GitLab: adapt [issue-tracker-gitlab.md](issue-tracker-gitlab.md) with the actual project.
- Local Markdown: use [issue-tracker-local.md](issue-tracker-local.md).
- Linear or another tracker: discover operation schemas and actual teams, projects, labels, statuses, and relationship support. Record concrete identifiers and verified operations for reading, creating, commenting, labeling/status changes, closing, parent links, blockers, and wayfinding claim/resolution. Return proposed remote mutations through the normal approval path. Do not include token values.

A selected GitHub or GitLab tracker needs a reachable project. Verify the intended destination with `gh repo view` or `glab repo view`, using explicit repository targeting where needed. If no matching remote exists, discover the intended URL or ask only when unavailable. Propose `git init` or `git remote add` as needed, obtaining specific approval for repository initialization/configuration rather than assuming routine ownership covers them. Follow `git-conventions` for any branch/worktree operations; headless workers return exact proposals to the parent. After initialization, complete the exclusion safeguards above before writing artifacts. Stop affected tracker setup if access or approval is missing; do not claim it is configured.

Keep upstream's PR/MR request-surface flag off by default. Do not raise an unnecessary choice; users can explicitly change it later.

### B. Triage vocabulary

Map `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, and `wontfix` to actual labels/statuses using [triage-labels.md](triage-labels.md). Prefer existing equivalents over duplicate labels. For local Markdown, these strings can be local statuses without creating anything remotely. Missing remote labels are proposals until approved and successfully created. Record that distinction honestly.

When `triage` is not installed, skip triage vocabulary configuration. When it is installed and the choice is unresolved, recommend the default five-role mapping and ask whether to keep it. Collect overrides only when needed. Create missing selected remote labels through the approved parent route; preserve unapplied proposals when approval is absent.

### C. Domain and standards

Default to workspace `GLOSSARY.md` and `adr/`. Offer `GLOSSARY-MAP.md` plus `domains/<context>/` only when actual bounded contexts justify it. Record existing authoritative documents as read-only references in `domain.md`; never move, overwrite, or untrack them. Use [domain.md](domain.md) for consumer rules. Discover genuine terminology and verified coding standards. Do not invent either.

Ask where new ADRs live, unless `domain.md` already records it. Recommend workspace `adr/`. Record the answer under `## ADR location` in `domain.md`:

- Workspace `adr/` (and `domains/<context>/adr/`): the default.
- GitHub wiki: verify with `gh repo view --json hasWikiEnabled`. Clone `<repository-url>.wiki.git` into `<workspace>/wiki/` after the `git-conventions` agreement; the clone fails until the wiki has a first page, which the user creates in the web UI. `wiki/` is never versioned in the project repository. Record the wiki URL, the clone path and the page name pattern `ADR-NNNN-slug`.
- Another place the user names: record its path or URL and how an agent writes there.

### D. Hermes board

Ask whether work in this repo is tracked on the Hermes kanban board, unless `issue-tracker.md` already says. The board is the user's own tracking copy: cards point at this repo's tickets, and Hermes roles launch agents from them. Recommend yes when the repo is under `~/dev` and the Hermes board MCP (`hermes-board`) is connected. Record the answer and the repo's absolute path in `issue-tracker.md` under `## Hermes board`; `to-tickets` and the Hermes coordinator read it there.

### E. Project skills

Project-specific skills, such as generated verification skills, live in `<workspace>/skills/<name>/SKILL.md`, never in a tracked skill folder. No harness reads that folder on its own, so link it from the folders each harness discovers at the Git root:

| Link at the Git root | Read by |
| --- | --- |
| `.claude/skills` | Claude Code |
| `.agents/skills` | omp, and Hermes once the root is trusted |

Create `<workspace>/skills/` and, for each link, a relative symlink to it (`.claude/skills -> ../.dev-artifacts/skills`), creating the parent folder if needed. When `skills/` is versioned (section F), the links are versioned with it; otherwise append each link path to the resolved exclusion file, anchored to the root with a leading `/` (`/.claude/skills`), using the same append rules as `.dev-artifacts/`. When the target already exists as a real or tracked folder, leave it untouched: link each project skill individually inside it (`.claude/skills/<name> -> ../../.dev-artifacts/skills/<name>`) and exclude each link path the same way. Hermes loads `.agents/skills` only from trusted roots: give the user `hermes -p <profile> skills trust <git-root>` for each Hermes profile that works in this repo, because the agent cannot change Hermes configuration. A linked worktree has its own root without these links; skills there load only after the same links are created in that worktree.

### F. Versioning

In Git, ask whether workspace files will be committed to the project repository, unless a tracked `.dev-artifacts/.gitignore` or the exclusion line already answers it. Recommend local-only unless the user wants to share setup, decisions or project skills with the repository.

- **Local-only**: append exactly one `.dev-artifacts/` line to the resolved exclusion file if absent, retaining existing content and newline boundaries. The unanchored directory pattern covers initialization in a subdirectory.
- **Versioned**: ask which paths to version. The default set is the files that make the skills work plus shared decisions: `README.md`, `issue-tracker.md`, `triage-labels.md`, `domain.md`, `CODING_STANDARDS.md`, `GLOSSARY.md`, `GLOSSARY-MAP.md`, `domains/`, `adr/` and `skills/`. Everything else stays unversioned: specs, tickets and research live in the issue tracker. With the local Markdown tracker, tickets exist only in `features/`, so offer to add it. Write `.dev-artifacts/.gitignore` as an allowlist, and remove a `.dev-artifacts/` line this skill added to the exclusion file:

```gitignore
# setup-dev-skills: only re-included paths are versioned.
/*
!/.gitignore
!/README.md
!/issue-tracker.md
!/triage-labels.md
!/domain.md
!/CODING_STANDARDS.md
!/GLOSSARY.md
!/GLOSSARY-MAP.md
!/domains/
!/adr/
!/skills/
```

Change no other `.gitignore`, global excludes, or Git configuration. Setup only writes files; committing them follows `git-conventions`. Record the mode and versioned paths in `README.md`.

## 3. Confirm material changes

Present discovered tracker/project selection, label mapping, domain layout, ADR location, versioning mode and versioned paths, and any conflicts with prior choices. Resolve only unresolved material tradeoffs. Preserve existing user-edited documents and tracker decisions. Create missing documents; propose conflicting updates instead of replacing the directory. Do not add an Agent skills block to tracked context files.

## 4. Write shared prerequisites

Create these documents at the absolute workspace path, retaining existing content:

- `README.md`: purpose, selected project/tracker, versioning mode and versioned paths, document index, sharing/backup and exclusion limitations, and invocation examples: Claude `/setup-dev-skills`, `/grill-me`; omp `/skill:setup-dev-skills`, `/skill:grill-me`, with contextual loading via `read skill://code-review`.
- `issue-tracker.md`: selected tracker, concrete identifiers, complete verified operations, parents/blockers, wayfinding claims/resolutions, and the Hermes board answer.
- `triage-labels.md`: five-role mapping and any unapplied remote proposals.
- `domain.md`: domain layout, ADR location, consumer rules, and links to authoritative existing documents.
- `GLOSSARY.md`: discovered/agreed terms, or an honest empty glossary header pending real domain work.
- `CODING_STANDARDS.md`: relevant verified rules and references, not new invented standards.
- `skills/`: the project skills folder and its harness links from section E.

README indexes the lazy artifact locations from WORKFLOW.md. Do not create empty specs, ADRs, research reports, teaching missions, questionnaires, or tickets without task content.

## 5. Verify and report

In Git, run `git check-ignore -v` on all new supporting files and project skill links. Local-only: each is ignored by the intended local rule. Versioned: each path in the versioned set is not ignored, and a sample unversioned path such as `features/x/spec.md` is ignored by the workspace `.gitignore`. Confirm each link resolves to `<workspace>/skills/`. Check that tracked ignore/context files remain untouched. On rerun, preserve a user-added note, existing exclusion rules, and tracker decisions; avoid duplicate exclusion entries and create only missing prerequisites. Outside Git, report the exclusion limit rather than claiming files are ignored.

Report workspace's absolute path, tracker, existing authoritative sources, created/preserved documents, and unapplied remote proposals. Explain that users can edit the workspace documents; reruns fill gaps without resetting their choices. Other skills reuse the nearest initialized workspace within this checkout.
