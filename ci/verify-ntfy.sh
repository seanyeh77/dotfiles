#!/usr/bin/env bash
# CI: the ntfy hook (claude/ntfy-hook.js) pushes the turns it should and skips the ones that only
# say Claude is waiting. No network: NTFY_CURL is a fake curl that records what it was given.
# Usage: bash ci/verify-ntfy.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=0
check() { if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; failed=$((failed + 1)); fi; }

t="$(mktemp -d)"
mkdir -p "$t/config/dotfiles"
printf '#!/bin/sh\n{ printf "%%s\\n" "$@"; cat; } > "%s/args"\n' "$t" > "$t/curl"; chmod +x "$t/curl" # arguments, then the -K config from stdin

# stop EXPECT MESSAGE [VAR=VALUE...]: a Stop event with that last message; EXPECT is push or skip.
# The variables go in the hook's environment (XDG_CONFIG_HOME: never this machine's own ntfy file).
stop() {
  local want="$1" msg="$2" got=skip; shift 2
  rm -f "$t/args"
  MSG="$msg" node -e 'process.stdout.write(JSON.stringify({ hook_event_name: "Stop", last_assistant_message: process.env.MSG, cwd: "/tmp" }))' \
    | env XDG_CONFIG_HOME="$t/config" NTFY_TOPIC=test NTFY_CURL="$t/curl" "$@" node claude/ntfy-hook.js
  # curl is detached: give it up to 2 s to start (a skipped turn waits the whole time)
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$t/args" ] && { got=push; break; }; sleep 0.2; done
  [ "${#msg}" -le 60 ] || msg="${msg:0:60}..."
  [ "$got" = "$want" ]; check "$want${*:+ ($*)}: $msg" $?
}

stop skip "Waiting."
stop skip "Waiting for CI on #11 and #12:"
stop skip "Step 0 搜尋還在跑，等它回報。"
stop skip "Review E: 73/100. Still waiting on A, B, D, F."
stop skip "The build is running in the background; I will pick it up when it finishes."
stop push "All 4 evaluation jobs finished."
stop push "Waiting for your input: should I delete the old checkpoints?"
stop push "還在跑，要不要先看目前的結果"
# a long report is sent even when it has one of the words
long="All 4 evaluation jobs finished after waiting on the queue for an hour."
while [ "${#long}" -le 300 ]; do long="$long Job results: accuracy 0.91, loss 0.23, 12 minutes."; done
stop push "$long"
# the switch: the environment, then ~/.config/dotfiles/ntfy; the environment wins
stop push "Waiting." NTFY_SKIP_WAITING=0
stop skip "Waiting." NTFY_SKIP_WAITING=1
printf 'NTFY_SKIP_WAITING=0\n' > "$t/config/dotfiles/ntfy"
stop push "Waiting."
stop skip "Waiting." NTFY_SKIP_WAITING=1
printf 'NTFY_SKIP_WAITING=1\n' > "$t/config/dotfiles/ntfy"
stop skip "Waiting."
stop push "Waiting." NTFY_SKIP_WAITING=0
# what is sent is the message itself
stop push "All 4 evaluation jobs finished."
grep -q 'title.*Claude is done' "$t/args" && grep -q 'All 4 evaluation jobs finished' "$t/args"
check "the push has the title and the message" $?

rm -rf "$t"
echo "========== ntfy: $failed failed =========="
exit "$failed"
