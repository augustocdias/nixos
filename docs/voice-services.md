# Voice services reference

The [macmini host reference](system.md#macos-nix-darwin-host--macmini) owns launchd daemon setup, model loading, and logging failure modes.

All services here run on `macmini` except the Laya client, which is a Home Assistant component on the Pi. Hermes runs on mac-hermes (see [Household profiles](coding-agents.md#household-profiles)); it reaches this host's Ollama over the LAN.

## Laya

A local fast path for voice commands in front of the Ollama conversation agent. It has three parts:

- **Server** (`modules/services/laya/laya.nix`): `laya.serve` as a launchd daemon on port 8000. It is LAN-reachable with no auth on purpose, because it can only score questions and never acts. `LAYA_REVISION=reviewed` keeps weights tied to the package version.
- **Translator** (`modules/services/libretranslate/libretranslate.nix`): LibreTranslate with en and pt only, on port 5001 with no auth. Port 5001 avoids the macOS AirPlay listener on 5000; leave AirPlay alone. Argos derives every path from `HOME` and `XDG_*_HOME`, so all of them must point into the state directory or models land in the wrong place. The `flask-swagger-ui` override exists because the pinned nixpkgs recipe still calls a `setup.py` that upstream removed.
- **Client** (`modules/services/home-assistant/laya/`): our own HA conversation agent, domain `laya`. It is written from scratch because the upstream `home-assistant-jev`/`-laya` retrieval breaks on pt-BR. Anything uncertain, any question, and any multi-step request goes unchanged to the fallback (Ollama) agent. Laya being down also escalates.

The server and translator URLs live in the HA config entry. After changing a port, reconfigure the existing entry; the reconfigure flow keeps the entry identity and options.

### Pipeline rules

`pipeline.py` documents its own design. Keep these properties when changing it:

- Laya only chooses among given options; it never generates. Numbers come from the text, and the chosen action decides what a number means.
- Keep each choice small. Round 2 asks the verb question twice with options reversed, and both answers must agree.
- Option keys are human-readable labels, since Laya reads `"key: description"`. `Planner._ids` maps answers back to ids.
- The device is grounded in the text through entity and area names and aliases, never chosen by the model alone. Aliases are what make pt-BR work: an entity without a Portuguese alias is reachable only in English.
- Translation feeds the model, never the grounding. Names and numbers are matched against what was said, and against the translation only when the original names nothing.
- The request language comes from the Assist pipeline, not from detection. This needs one Assist pipeline per language (EN, BR) with conversation language `*`. The fallback LLM always gets the original words.
- Yes/no questions are badly calibrated on this model. Use choices for anything that matters.
- Area-wide requests ("all the lights") escalate.

### Evaluation

`modules/services/home-assistant/laya-eval/eval.py` runs the same `pipeline.py` against a live server; its docstring and `--help` cover the flags. WRONG (an action taken that should not have been) is the number that matters; escalations only cost latency. Before enabling Laya in an Assist pipeline, measure on the macmini with `--url http://macmini.local:8000` and `--translate http://macmini.local:5001`, and require zero WRONG. `cases.json` is a small set, so grow it before trusting a zero.

Dump the HA snapshot fresh into a temp file each run, and include each exposed entity's registry aliases. A snapshot without aliases understates both languages.

## Open WebUI

Open WebUI listens on `0.0.0.0:8080`, LAN-bound with password authentication. LAN HTTP does not encrypt passwords or conversations.

- **`STATIC_DIR` must be redirected.** Its default sits inside the read-only store path, and open-webui copies assets into it on every start. `DATA_DIR`, `HF_HOME`, and `SENTENCE_TRANSFORMERS_HOME` live under `/var/lib/open-webui` for the same reason.
- **`HOST` and `PORT` are not environment variables.** `serve` takes them as CLI options, and `env.HOST` is silently ignored. Pass the bind address with `--host`.
- **`ENABLE_PERSISTENT_CONFIG = "False"` keeps the Nix authoritative.** With the default, the database overrides the environment after first boot. The trade is that settings changed in the admin UI do not persist; declare them in Nix.
- **Routing.** Open WebUI talks to the local Ollama daemon (`OLLAMA_BASE_URL=http://127.0.0.1:11434`) and offers every model it has pulled; `ollamaModels` in `ollama.nix` decides which. The OpenAI API is off.
- **Fail-closed bootstrap.** The start wrapper waits for the signing secret and both initial passwords. `_bootstrap.py` refuses to run while an old listener is up, backs up the database once to `webui.db.pre-hermes.bak`, migrates, and reconciles accounts. Augusto keeps a fixed UUID and history as `augusto@localhost`; Livia is an ordinary user, `livia@localhost`. An identity journal makes bootstrap resumable without resetting later password changes. Any missing credential or identity conflict keeps the listener down.
- **Shared models.** Ollama's models have no WebUI model rows, and WebUI hides a model without one from non-admin users, so `BYPASS_MODEL_ACCESS_CONTROL` is on and both people see every model. Chats and history stay per account; models and presets Augusto creates in the workspace are visible to Livia too.
- **System-level sops.** This aspect imports `sops-nix.darwinModules.sops` for all of macmini and points `age.keyFile` at the key the Home Manager `secrets` aspect provisions. Activation therefore depends on a path inside the user's home.

### Tools

Tools are rows in WebUI's `tool` table. `_tools.nix` pins their sources, and the `open-webui-tools` daemon imports them through the authenticated API.

- **The attr name in `_tools.nix` is the tool id**, the table's caller-supplied primary key. It must equal the installed row's id, or a duplicate tool appears. Ids must be lowercase Python identifiers, so `ask-user` becomes `ask_user`.
- **The API enforces upsert.** `create` rejects an existing id and `update` rejects a missing one, so the importer lists ids and picks the matching call. `update` never writes `valves`, so tool configuration survives. `specs` and the manifest are re-derived from source on every write.
- **The importer mints its own session token.** It signs with `WEBUI_SECRET_KEY` and reads the admin id and current `session_stamp` read-only from SQLite. Password changes invalidate older tokens even without Redis.
- **Frontmatter pip installs are off**, because they would install into the read-only store. Supply a tool's `requirements` through the package's Python environment instead, as `osm` does.
