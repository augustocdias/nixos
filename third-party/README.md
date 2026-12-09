# Third-party credits

Licenses and provenance for text copied or adapted into this repository. Nothing here is installed or loaded by any harness.

## Credits

- **Matt Pocock**: [mattpocock/skills](https://github.com/mattpocock/skills). The curated skills in `modules/programs/agent-shared/skills/` (all except `git-conventions` and `unslop`). MIT, see `mattpocock-skills/LICENSE`; provenance and local adaptations are in `mattpocock-skills/UPSTREAM.md`.
- **Aleksei Ulianov / Sprut_AI**: [hermes-researcher-agent](https://github.com/AlekseiUL/hermes-researcher-agent). The research method, mode reference and brief template in `agent-shared/skills/research/` adapt this source alongside the existing Matt Pocock workflow. MIT, see `hermes-researcher-agent/LICENSE`; revision and adaptations are in `hermes-researcher-agent/UPSTREAM.md`.
- **Dex Horthy**: the `show-me` skill from [humanlayer](https://github.com/humanlayer/humanlayer). The visual menu in the `pr` skill, see `mattpocock-skills/pr-CREDITS.md`.
- **Lauren Tan**: [pstack](https://github.com/cursor/plugins/tree/main/pstack). The `unslop` skill in `modules/programs/agent-shared/skills/`. MIT, see `pstack/LICENSE`.
- **Julius Brussee**: [Caveman](https://github.com/JuliusBrussee/caveman). The chat-style rules (`agent-shared/style/chat.md`), the one-line finding format in `skills/code-review`, and the commit rules in `skills/git-conventions`. Apache-2.0, see `caveman/`.
- **Dietrich Gebert**: [Ponytail](https://github.com/DietrichGebert/ponytail). The engineering rules (`agent-shared/style/ponytail.md`) and the quality checklist in `skills/code-review`. MIT, see `ponytail/LICENSE`.
- **MINT**: [jgrep](https://github.com/kyu1204/jgrep). The work-only skill in `modules/services/work/skills/jgrep/`. MIT, see `jgrep/LICENSE`.

## Caveman

- Source revision: `9b68f7ed12b05e7efaff18e65c5a3fc2849fd0a4` (4.0.1).
- Copyright 2026 Julius Brussee.
- License: Apache License 2.0 (`caveman/LICENSE`). `caveman/NOTICE` and the pre-3.0.0 MIT notice (`caveman/LICENSE-MIT`) are carried verbatim.
- Copied from: `skills/caveman/SKILL.md`, into `agent-shared/style/chat.md`.
- Modifications (Apache-2.0 §4b):
  - Condensed the rules to the default intensity.
  - Removed the frontmatter, the `/caveman` level switching, the ultra/wenyan aliases, status reporting and hook-based activation. The rules load as always-on context instead.
  - Folded the caveman-review one-line finding format into `skills/code-review`.
  - Folded the caveman-commit rules into `skills/git-conventions`.
  - Pointed persisted prose to the `unslop` skill.
  - Applied the rules to saved text too: commits, docs, comments and tickets no longer switch to plain prose.
  - Renamed the file and rewrote the rules for a reader whose first language is Portuguese: replies get short by saying fewer things, and a word list replaces jargon with plain words.

## pstack

- Source revision: `c742dd61706fbacc1b95f1a20b7b988cf096ce6c` of [cursor/plugins](https://github.com/cursor/plugins).
- Copyright (c) 2026 Lauren Tan.
- License: MIT (`pstack/LICENSE`).
- Copied from: `pstack/skills/unslop/SKILL.md`, into `agent-shared/skills/unslop/SKILL.md`.
- Modifications:
  - Removed `disable-model-invocation` and rewrote the description so the skill loads for saved prose.
  - Added a scope line: the chat style sets the voice for chat and saved prose.
  - Removed upstream rules 20, 22, 23, 24, 28 and 31, which the chat style states, and rule 33, which contradicts it, then numbered the remaining rules 1–21. Upstream rule numbers no longer match.

## Ponytail

- Source revision: `96608e078b2d5ea607c5c3b8b5a54d1c1fba6846` (5.3.3).
- Copyright (c) 2026 DietrichGebert.
- License: MIT (`ponytail/LICENSE`).
- Copied from: `skills/ponytail/SKILL.md`, filtered to the `full` level (as `hooks/ponytail-instructions.js` does), into `agent-shared/style/ponytail.md`.
- Modifications:
  - Removed the frontmatter, the levels table and level switching.
  - Folded the `ponytail-review` checklist into `skills/code-review`.

All managed harnesses use the local chat style and Ponytail rules. Updating these copies is a manual copy-and-review operation, independent of system package updates.

## jgrep

- Source: [`jevgrep` 0.6.0 npm archive](https://registry.npmjs.org/jevgrep/-/jevgrep-0.6.0.tgz), repository revision `fedcb464f3be7aafc96c53d2d15e24e68cd22e8b`.
- Archive SHA-256: `sha256-CXhFmil3Zpip/6eWyKY6Bxng3W/Hqwh5l1fD1iJ7M6M=`.
- Copyright (c) 2026 MINT.
- License: MIT (`jgrep/LICENSE`).
- Copied verbatim from `package/skills/jgrep/SKILL.md` into `modules/services/work/skills/jgrep/SKILL.md`.
- The package and skill have separate update lifecycles. Update the skill manually after review.
