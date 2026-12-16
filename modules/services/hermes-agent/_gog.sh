# gog for the assistant: fixed safety settings, and a JSON backup of every event before it changes.
# limit: this stops mistakes, not injected mail; a terminal can still run the unwrapped gog.
set -euo pipefail

export GOG_HOME=@home@
export GOG_KEYRING_BACKEND=file
# The sandbox that holds the keyring also holds any password source, so a password adds nothing.
export GOG_KEYRING_PASSWORD=
export GOG_JSON=1 GOG_WRAP_UNTRUSTED=1 GOG_GMAIL_NO_SEND=1
# Exact commands only: no sending, no draft deletion or overwrite, no token export, no calendar sharing.
export GOG_ENABLE_COMMANDS_EXACT=auth.list,auth.status,auth.add,auth.credentials.set,gmail.search,gmail.get,gmail.thread.get,gmail.labels.list,gmail.drafts.list,gmail.drafts.get,gmail.drafts.create,gmail.drafts.reply,gmail.watch.start,gmail.watch.status,calendar.calendars,calendar.events,calendar.event,calendar.search,calendar.freebusy,calendar.conflicts,calendar.create,calendar.update,calendar.delete
unset GOG_ENABLE_COMMANDS GOG_DISABLE_COMMANDS GOG_ACCESS_TOKEN GOG_READONLY

refuse() {
  echo "gog wrapper: $1" >&2
  exit 6
}

positional=()
for arg in "$@"; do
  case $arg in
    # Command-line flags override the environment above.
    --enable-commands* | --disable-commands* | --gmail-no-send* | --no-gmail-no-send* | --wrap-untrusted* | --no-wrap-untrusted* | --access-token* | --home* | --client*)
      refuse "$arg is fixed by the wrapper" ;;
    --send-updates=none) ;;
    --send-updates*) refuse "guests are never notified; leave out --send-updates" ;;
    -*) ;;
    *) positional+=("$arg") ;;
  esac
done

# Back up an event before update or delete; refuse the change when the backup fails.
# Flag values such as `-a me@x.com` also land in positional, so find the subcommand anywhere.
for ((i = 0; i + 1 < ${#positional[@]}; i++)); do
  [[ ${positional[i]} == calendar ]] || continue
  case ${positional[i + 1]} in
    update | edit | set | delete | rm | del | remove)
      calendar=${positional[i + 2]:-} event=${positional[i + 3]:-}
      [[ -n $event ]] || refuse "put the calendar and event ids right after '${positional[i + 1]}'"
      mkdir -p "$GOG_HOME/backups"
      backup="$GOG_HOME/backups/$(date -u +%Y%m%dT%H%M%SZ)-${positional[i + 1]}-${event//\//_}.json"
      @gog@ calendar event "$calendar" "$event" >"$backup" || {
        rm -f "$backup"
        refuse "could not back up event $event; nothing changed"
      }
      echo "gog wrapper: saved the event before this change to $backup" >&2
      ;;
  esac
  break
done

exec @gog@ "$@"
