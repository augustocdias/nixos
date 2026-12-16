"""Webhook script for the gmail route: keep messages that carry the user's Gmail label "hermes",
from a Gmail filter or added by hand, and render them as one text block. Empty output tells Hermes to drop
the event. A Gmail watch can report other mail in the same batch, so this filter is the gate."""
import json
import os
import subprocess
import sys
from pathlib import Path

LABEL = "hermes"
SEEN_MAX = 1000
ENV = {"GOG_HOME": "@home@", "GOG_KEYRING_BACKEND": "file", "GOG_KEYRING_PASSWORD": "", "GOG_JSON": "1"}


def label_id():
    """Gmail lists user labels by id (Label_123), so resolve the name on each batch."""
    out = subprocess.run(["@gog@", "gmail", "labels", "list"], env={**os.environ, **ENV},
                         capture_output=True, text=True, check=True, timeout=20).stdout
    # Case-insensitive, like gog's own --label lookup, so a Gmail label named "Hermes" matches too.
    return next((label["id"] for label in json.loads(out).get("labels", [])
                 if label.get("name", "").lower() == LABEL), None)


def render(messages):
    return "\n\n---\n\n".join(
        f"From: {m.get('from', '')}\nTo: {m.get('to', '')}\nSubject: {m.get('subject', '')}\n"
        f"Date: {m.get('date', '')}\nGmail id: {m.get('id', '')}\n\n{m.get('body') or m.get('snippet', '')}"
        for m in messages
    )


def keep(payload, wanted, seen):
    return [m for m in payload.get("messages", [])
            if wanted and wanted in m.get("labels", []) and m.get("id") not in seen]


if __name__ == "__main__":
    # labelAdded events repeat for any later label change (a star, say), so each message goes once.
    # limit: only the last SEEN_MAX ids are kept; revisit if one label holds more mail than that.
    seen_file = Path("@home@") / "hermes-seen"
    seen = seen_file.read_text().split() if seen_file.exists() else []
    messages = keep(json.load(sys.stdin), label_id(), set(seen))
    if messages:
        seen_file.write_text("\n".join((seen + [m["id"] for m in messages])[-SEEN_MAX:]) + "\n")
        print(json.dumps({"mail": render(messages)}))
