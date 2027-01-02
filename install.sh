#!/usr/bin/env bash
# shellcheck disable=SC2088 # "~/..." in messages is meant literally
case ":${SHELLOPTS:-}:" in *:posix:*) DOTFILES_POSIX=1 ;; *) DOTFILES_POSIX=0 ;; esac
if [ -z "${BASH_VERSION:-}" ] || [ "$DOTFILES_POSIX" = 1 ]; then
  DOTFILES_URL="${DOTFILES_URL:-https://seanyeh77.github.io/dotfiles}"
  if ! command -v bash >/dev/null 2>&1; then echo "xx this installer needs bash; install bash and run it again" >&2; exit 1; fi
  case "${0:-}" in
    *install.sh) [ -f "$0" ] && exec bash "$0" "$@" ;;
  esac
  echo "==> re-running with bash" >&2
  if command -v curl >/dev/null 2>&1; then curl -fsSL "$DOTFILES_URL" | bash -s -- "$@"; else wget -qO- "$DOTFILES_URL" | bash -s -- "$@"; fi
  DOTFILES_RC=$?
  [ -t 0 ] || cat >/dev/null 2>&1
  exit $DOTFILES_RC
fi
{
set -euo pipefail
DOTFILES_REPO="${DOTFILES_REPO:-https://github.com/seanyeh77/dotfiles}"
DOTFILES_DIR="${DOTFILES_DIR:-}"
if [ -n "$DOTFILES_DIR" ]; then DOTFILES_DIR="$(CDPATH='' cd -- "$DOTFILES_DIR" 2>/dev/null && pwd -P || echo "$DOTFILES_DIR")"; fi
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="$CONFIG_HOME/dotfiles"   # env.sh, git hooks, installed version, saved answers
has()  { command -v "$1" >/dev/null 2>&1; }

# ---------- Output ----------
INSTALL_LOG="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/install.log"
mkdir -p "$(dirname "$INSTALL_LOG")"; : > "$INSTALL_LOG"
exec 3>&1 4>&2
UI=0
if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] && [ "${DOTFILES_PLAIN:-0}" != 1 ]; then UI=1; fi
HAS_TTY=0; ( exec </dev/tty ) 2>/dev/null && HAS_TTY=1
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) UTF=1 ;; *) UTF=0 ;; esac
ESC=$'\033'
TB="${ESC}[1m"; TD="${ESC}[2m"; TG="${ESC}[32m"; TY="${ESC}[33m"; TR="${ESC}[31m"; TC="${ESC}[36m"; TN="${ESC}[0m"
if [ "$UI" = 1 ]; then B="$TB"; D="$TD"; G="$TG"; Y="$TY"; R="$TR"; C="$TC"; N="$TN"
else B=""; D=""; G=""; Y=""; R=""; C=""; N=""; fi
if [ "$UTF" = 1 ]; then
  S_OK="✓"; S_BAD="✗"; S_WARN="!"; S_NEW="+"; S_UP="↑"; S_TO="→"; S_DOT="·"; S_ON="◉"; S_OFF="○"; S_ELL="…"; S_BAR="┃"; S_FOLD="▸"; S_OPEN="▾"
  SPIN_FRAMES=("⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏")
else
  S_OK="ok"; S_BAD="xx"; S_WARN="!"; S_NEW="+"; S_UP="^"; S_TO="->"; S_DOT="-"; S_ON="[x]"; S_OFF="[ ]"; S_ELL="..."; S_BAR="|"; S_FOLD="+"; S_OPEN="-"
  SPIN_FRAMES=("|" "/" "-" "\\")
fi
COLS=80; ROWS=24
term_cols() { # -> COLS, ROWS
  local r="" c=""; [ "$HAS_TTY" = 0 ] || read -r r c <<< "$(stty size </dev/tty 2>/dev/null || true)"
  case "$c" in ''|*[!0-9]*) ;; *) [ "$c" -gt 20 ] && COLS="$c" ;; esac
  case "$r" in ''|*[!0-9]*) ;; *) [ "$r" -gt 3 ] && ROWS="$r" ;; esac
  return 0
}
term_cols
[ "$UI" = 1 ] && exec >>"$INSTALL_LOG" 2>&1
SPIN_PID=""; STEP_LABEL=""; STEP_T0=0; STEP_BAD=0; STEP_MSGS=()
TILDE="~" # for ${PATH_VAR/#$HOME/$TILDE}: a literal ~ there is expanded (bash 4.3+) or keeps its \ (3.2)
last_line() { tail -n 1 "$1" 2>/dev/null | tr -d '\r' | sed "s/${ESC}\[[0-9;?]*[A-Za-z]//g; /^==> /d; /^!! /d" || true; }
doing() { # doing TEXT [LOG]: what the current step is at, shown behind it instead of the log's last line,
  # with what the package manager writes to LOG in a few words: "updating node 1/3: downloading icu4c"
  [ -z "$1" ] || printf '   %s\n' "$1"
  printf '%s\n%s\n' "$1" "${2:-}" > "$TMP/doing"
}
pm_doing() { # pm_doing LOG: the last thing brew, apt, dnf, pacman or zypper said it does; nothing when unclear
  tail -n 60 "$1" 2>/dev/null | tr '\r' '\n' | sed "s/${ESC}\[[0-9;?]*[A-Za-z]//g" | awk '
    function say(verb, name) { sub(/[:,(].*/, "", name); sub(/\.+$/, "", name); out = name == "" ? out : verb " " name }
    function rpm(name) { if (!sub(/-[0-9]+:.*$/, "", name)) sub(/-[^-]+-[^-]+$/, "", name); sub(/-$/, "", name); return name }
    /\[t=[0-9]+s\]$/                    { out = ""; next }                    # an earlier step
    /^==> Fetching downloads for/       { out = "downloading"; next }
    /^==> Fetching dependencies for/    { out = "downloading"; next }
    /^==> Fetching /                    { say("downloading", $3); next }
    $2 == "Bottle" && $3 != "Manifest"  { say("downloading", $3); next }
    /^==> Installing dependencies for/  { next }
    /^==> Installing .* dependency: /   { sub(/.* dependency: /, ""); say("installing", $1); next }
    /^==> (Installing|Upgrading) [^ ]+$/ { say("installing", $3); next }
    /^==> Pouring /                     { sub(/--.*/, "", $3); say("installing", $3); next }
    /^==> Running `brew cleanup/        { out = "cleaning up"; next }
    /^Get:[0-9]+ /                      { say("downloading", $5); next }      # apt
    /^Unpacking /                       { say("installing", $2); next }
    /^Setting up /                      { say("setting up", $3); next }
    /^Processing triggers for /         { out = "finishing"; next }
    /^\[ *[0-9]+\/[0-9]+\] Installing / { sub(/^\[[^]]*\] Installing /, ""); say("installing", rpm($1)); next } # dnf 5
    /^\[ *[0-9]+\/[0-9]+\] [^ ]+-[0-9]+:/ { sub(/^\[[^]]*\] /, ""); say("downloading", rpm($1)); next }
    /^ *Installing +: /                 { say("installing", rpm($3)); next }  # dnf 4, yum
    /^\([0-9]+\/[0-9]+\): .*\.rpm /     { say("downloading", rpm($2)); next }
    /^Retrieving: /                     { say("downloading", rpm($2)); next } # zypper
    /^\( *[0-9]+\/[0-9]+\) Installing: / { sub(/^\([^)]*\) Installing: /, ""); say("installing", rpm($1)); next }
    /^ [^ ]+-[^-]+-[^-]+-[^-]+ downloading\.\.\./ { sub(/-[^-]+-[^-]+-[^-]+$/, "", $1); say("downloading", $1); next } # pacman
    /^(installing|upgrading) [^ ]+\.\.\.$/ { say("installing", $2); next }
    END { print out }' || true
}
step_detail() { # step_detail LOG: the text behind the spinner
  local text="" log="" act=""
  if [ -n "${TMP:-}" ] && [ -s "$TMP/doing" ]; then
    { IFS= read -r text; IFS= read -r log; } < "$TMP/doing" || true
    [ -z "$log" ] || act="$(pm_doing "$log")"
    printf '%s' "$text${text:+${act:+: }}$act"
  else last_line "$1"; fi
}
spin_line() { # spin_line FRAME LABEL SECONDS TEXT: "⠋ label 12s  text", cut to the window
  local lab="${2:0:$((COLS > 30 ? COLS - 16 : 14))}" d w
  d="$4"; w=$((COLS - ${#lab} - 14)); [ "$w" -gt 0 ] || w=0
  printf '\r%s[K  %s%s%s %s %s%ss  %s%s' "$ESC" "$TC" "$1" "$TN" "$lab" "$TD" "$3" "${d:0:$w}" "$TN"
}
spin_start() {
  [ "$UI" = 1 ] || return 0
  local label="$1" t0="$SECONDS"
  (
    trap - INT TERM; exec 2>/dev/null
    i=0
    while :; do
      [ $((i % 5)) = 0 ] && term_cols
      spin_line "${SPIN_FRAMES[$((i % ${#SPIN_FRAMES[@]}))]}" "$label" "$((SECONDS - t0))" "$(step_detail "$INSTALL_LOG")" >&3
      i=$((i + 1)); sleep 0.2 2>/dev/null || sleep 1
    done
  ) &
  SPIN_PID=$!
}
spin_stop() {
  if [ -n "$SPIN_PID" ]; then
    kill "$SPIN_PID" 2>/dev/null || true; wait "$SPIN_PID" 2>/dev/null || true; SPIN_PID=""
    printf '\r%s[K' "$ESC" >&3
  fi
}
step_end() { # finish the current step: "✓ label (12s)", or "!" when something in it failed
  [ -n "$STEP_LABEL" ] || return 0
  if [ "$UI" = 1 ]; then
    spin_stop
    if [ "$STEP_BAD" = 1 ]; then m="$Y$S_WARN$N"; else m="$G$S_OK$N"; fi
    printf '  %s %s %s(%ss)%s\n' "$m" "$STEP_LABEL" "$D" "$((SECONDS - STEP_T0))" "$N" >&3
    for r in ${STEP_MSGS[@]+"${STEP_MSGS[@]}"}; do printf '    %s%s\n' "$r" "$N" >&3; done
  fi
  STEP_LABEL=""; STEP_MSGS=()
}
step() { # step LABEL: start a step (and end the previous one)
  step_end
  STEP_LABEL="$*"; STEP_T0="$SECONDS"; STEP_BAD=0; [ -z "${TMP:-}" ] || rm -f "$TMP/doing"
  printf '==> %s [t=%ss]\n' "$*" "$SECONDS"   # the log, or the screen when not on a terminal
  spin_start "$*"
}
log() { # an information line
  if [ "$UI" = 1 ]; then printf '\r%s[K  %s%s%s %s\n' "$ESC" "$C" "$S_DOT" "$N" "$*" >&3; fi
  printf '==> %s\n' "$*"
}
note() { # a detail, shown under the current step
  if [ "$UI" = 1 ] && [ -n "$STEP_LABEL" ]; then STEP_MSGS+=("$D$*$N")
  elif [ "$UI" = 1 ]; then printf '\r%s[K    %s%s%s\n' "$ESC" "$D" "$*" "$N" >&3; fi
  printf '   %s\n' "$*"
}
warn() {
  if [ "$UI" = 1 ]; then printf '\r%s[K  %s%s%s %s\n' "$ESC" "$Y" "$S_WARN" "$N" "$*" >&4; fi
  printf '!! %s\n' "$*" >&2
}
die() {
  DIED=1
  spin_stop
  if [ "$UI" = 1 ]; then
    printf '\n  %s%s%s %s\n' "$R" "$S_BAD" "$N" "$*" >&4
    printf '    %sfull log: %s%s\n' "$D" "$INSTALL_LOG" "$N" >&4
  fi
  printf 'xx %s\n' "$*" >&2
  exit 1
}
on_screen() { # on_screen CMD...: run a command that may ask something (a password) on the terminal
  local rc=0
  spin_stop
  "$@" >&3 2>&4 || rc=$?
  [ -n "$STEP_LABEL" ] && spin_start "$STEP_LABEL"
  return "$rc"
}
# ---------- Parallel jobs ----------
J_NAMES=(); J_PIDS=(); J_T0=()
job() { # job NAME LABEL FUNCTION
  local name="$1" label="$2"; shift 2
  local jd="$TMP/job.$name"
  : > "$jd.res"; : > "$jd.log"; echo "$label" > "$jd.label"; echo "$label" > "$jd.name"; rm -f "$jd.rc"
  (
    trap - EXIT INT TERM
    SPIN_PID=""; STEP_LABEL=""; JD="$jd"
    did()       { printf 'did\t%s\n' "$*" >> "$JD.res"; }
    failed()    { printf 'failed\t%s\n' "$*" >> "$JD.res"; printf '!! not installed: %s\n' "$*"; }
    note()      { printf 'note\t%s\n' "$*" >> "$JD.res"; printf '   %s\n' "$*"; }
    warn()      { printf 'warn\t%s\n' "$*" >> "$JD.res"; printf '!! %s\n' "$*"; }
    step()      { printf '%s\n' "$*" > "$JD.label"; printf '==> %s [t=%ss]\n' "$*" "$SECONDS"; }
    die()       { printf 'failed\t%s\n' "$*" >> "$JD.res"; printf 'xx %s\n' "$*"; exit 1; }
    on_screen() { "$@"; }
    exec >> "$jd.log" 2>&1 </dev/null
    set +e; ( set -e; "$@" ); rc=$?
    echo "$rc" > "$jd.rc.tmp"; mv -f "$jd.rc.tmp" "$jd.rc" # appears only once written
  ) &
  J_NAMES+=("$name"); J_PIDS+=("$!"); J_T0+=("$SECONDS")
  [ "${SERIAL:-0}" = 1 ] && jobs_wait
  return 0
}
jobs_draw() { # jobs_draw [all], over the last draw. One line per job: its result once it is done (its .rc file
  # exists), else a spinner. When they do not fit in the window: the running ones first, and how many are left out
  local i jd lab rc m el n=${#J_NAMES[@]} room show=" "
  [ $((J_TICK % 5)) = 0 ] && term_cols
  room=$n; if [ "${1:-}" != all ] && [ "$n" -ge "$ROWS" ]; then room=$((ROWS - 2)); fi
  for m in running ended; do
    for i in "${!J_NAMES[@]}"; do
      if [ -f "$TMP/job.${J_NAMES[$i]}.rc" ]; then rc=ended; else rc=running; fi
      if [ "$rc" = "$m" ] && [ "$room" -gt 0 ]; then case "$show" in *" $i "*) ;; *) show="$show$i "; room=$((room - 1)) ;; esac; fi
    done
  done
  [ "$J_DRAWN" = 0 ] || printf '%s[%dA' "$ESC" "$J_DRAWN" >&3
  J_DRAWN=0
  for i in "${!J_NAMES[@]}"; do
    case "$show" in *" $i "*) ;; *) continue ;; esac
    J_DRAWN=$((J_DRAWN + 1))
    jd="$TMP/job.${J_NAMES[$i]}"; lab="$(cat "$jd.label" 2>/dev/null || true)"
    if [ -f "$jd.rc" ]; then
      lab="$(cat "$jd.name")" # done: the job's own name, not its last step
      rc="$(cat "$jd.rc")"; el="$(cat "$jd.time" 2>/dev/null || echo "$((SECONDS - J_T0[i]))")"
      if [ "$rc" = 0 ] && ! grep -q '^failed' "$jd.res"; then m="$G$S_OK$N"; else m="$Y$S_WARN$N"; fi
      printf '\r%s[K  %s %s %s(%ss)%s\n' "$ESC" "$m" "${lab:0:$((COLS > 30 ? COLS - 12 : 18))}" "$D" "$el" "$N" >&3
    else
      { spin_line "${SPIN_FRAMES[$((J_TICK % ${#SPIN_FRAMES[@]}))]}" "$lab" "$((SECONDS - J_T0[i]))" "$(last_line "$jd.log")"; echo; } >&3
    fi
  done
  if [ "$J_DRAWN" -lt "$n" ]; then
    printf '\r%s[K  %s%s %s more%s\n' "$ESC" "$TD" "$S_ELL" "$((n - J_DRAWN))" "$TN" >&3; J_DRAWN=$((J_DRAWN + 1))
  fi
  printf '%s[J' "$ESC" >&3
}
job_log() { # job_log JD: its output, for the main log
  printf '==> %s\n' "$(cat "$1.name")"; tr -d '\r' < "$1.log"
}
# bash loses a Ctrl-C now and then, or hangs with a busy processor, when it comes while bash waits for a command such as the
# many that draw the jobs. So a process that does nothing else takes it then and sends USR1, which has no such trouble
UI_INT=""
int_away() {
  [ -z "$UI_INT" ] || return 0
  rm -f "$TMP/int.ready" "$TMP/int.mine"; trap -p INT USR1 > "$TMP/int.traps"
  trap 'int_back; kill -INT "$$"' USR1
  (
    trap - EXIT TERM QUIT HUP USR1
    trap 'kill "$!"; [ ! -f "$TMP/int.mine" ] || { kill -USR1 "$$"; exit 0; }' INT; trap 'kill "$!"; exit 0' TERM QUIT HUP
    sleep 1 & trap -p INT > "$TMP/int.ready" # empty in bash 3.2, where a background process cannot take it: all stays as it was
    while kill -0 "$$"; do wait "$!"; sleep 1 & done
  ) >/dev/null 2>&1 </dev/null 3>&- 4>&- &
  UI_INT="$!"
}
int_back() { # the traps as they were; INT first, so that no Ctrl-C falls between
  local pid="$UI_INT" i=0
  [ -n "$pid" ] || return 0
  # a signal that comes before the process has its traps is lost, and the wait below would never end (jobs that end at once)
  while [ ! -e "$TMP/int.ready" ] && [ "$i" -lt 100 ]; do i=$((i + 1)); sleep 0.02; done
  # shellcheck disable=SC1091 # written by int_away
  { UI_INT=""; trap - INT; . "$TMP/int.traps"; trap : USR1; }
  kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true
  # shellcheck disable=SC1091
  { trap - USR1; . "$TMP/int.traps"; }
}
jobs_stop() { # the script ends early: end the jobs and all they started, parents first, and keep their logs
  local i jd pids="" list
  [ ${#J_NAMES[@]} -gt 0 ] || return 0
  for i in "${!J_NAMES[@]}"; do [ -f "$TMP/job.${J_NAMES[$i]}.rc" ] || pids="$pids ${J_PIDS[$i]:-}"; done
  list="$(ps -A -o pid= -o ppid= 2>/dev/null || sed 's/^\([0-9]*\) (.*) [A-Za-z] \([0-9]*\) .*/\1 \2/' /proc/[0-9]*/stat 2>/dev/null || true)"
  pids="$(printf '%s\n' "$list" | awk -v top="$pids" '
    { sub_of[$2] = sub_of[$2] " " $1 }
    END { n = split(top, q, " "); for (i = 1; i <= n; i++) { print q[i]; k = split(sub_of[q[i]], c, " "); for (j = 1; j <= k; j++) q[++n] = c[j] } }')"
  # shellcheck disable=SC2086 # one word per process
  [ -z "$pids" ] || kill $pids 2>/dev/null || true
  for i in "${!J_NAMES[@]}"; do
    jd="$TMP/job.${J_NAMES[$i]}"
    if [ "$UI" = 1 ]; then job_log "$jd" >> "$INSTALL_LOG"; else job_log "$jd"; fi
  done
  J_NAMES=()
}
jobs_wait() {
  local i jd n=${#J_NAMES[@]} left kind msg
  [ "$n" -gt 0 ] || return 0
  step_end
  J_TICK=0; J_DRAWN=0
  if [ "$UI" = 1 ]; then
    # Ctrl-Z off and typed keys not shown; not in the background, where stty would stop the script
    case "$(ps -o stat= -p $$ 2>/dev/null || true)" in *+*) tty_keys ;; esac
    printf '%s[?25l' "$ESC" >&3
    jobs_draw
  else
    for i in "${!J_NAMES[@]}"; do printf '==> started: %s [t=%ss]\n' "$(cat "$TMP/job.${J_NAMES[$i]}.name")" "$SECONDS"; done
  fi
  int_away
  while :; do
    # only one of the two may act on a Ctrl-C: a second signal would cut the cleaning up short
    if [ -s "$TMP/int.ready" ] && [ ! -f "$TMP/int.mine" ]; then : > "$TMP/int.mine"; trap '' INT; fi
    left=0
    for i in "${!J_NAMES[@]}"; do
      jd="$TMP/job.${J_NAMES[$i]}"
      if [ -f "$jd.rc" ]; then
        [ -f "$jd.time" ] || echo "$((SECONDS - J_T0[i]))" > "$jd.time"
      else left=$((left + 1)); fi
    done
    if [ "$left" = 0 ]; then [ "$UI" = 0 ] || jobs_draw all; break; fi
    [ "$UI" = 0 ] || jobs_draw
    J_TICK=$((J_TICK + 1)); sleep 0.2 2>/dev/null || sleep 1
  done
  int_back
  wait "${J_PIDS[@]}" 2>/dev/null || true
  if [ -n "$TTY_WAS" ]; then # keys typed meanwhile must not answer the next question
    stty min 0 time 0 </dev/tty 2>/dev/null && cat </dev/tty >/dev/null 2>&1 || true
    tty_back
  fi
  [ "$UI" = 1 ] && printf '%s[?25h' "$ESC" >&3
  for i in "${!J_NAMES[@]}"; do
    jd="$TMP/job.${J_NAMES[$i]}"
    if [ "$UI" = 1 ]; then job_log "$jd" >> "$INSTALL_LOG"
    else printf '==> %s: done (%ss)\n' "$(cat "$jd.name")" "$(cat "$jd.time")"; tr -d '\r' < "$jd.log"; fi
    while IFS="$(printf '\t')" read -r kind msg; do
      case "$kind" in
        did) DONE+=("$msg") ;;
        failed) FAILED+=("$msg")
                [ "$UI" = 1 ] && printf '    %snot installed: %s%s\n' "$Y" "$msg" "$N" >&3 ;;
        warn) [ "$UI" = 1 ] && printf '    %s%s%s\n' "$Y" "$msg" "$N" >&3 ;;
        note) [ "$UI" = 1 ] && printf '    %s%s%s\n' "$D" "$msg" "$N" >&3 ;;
      esac
    done < "$jd.res"
    if [ "$(cat "$jd.rc")" != 0 ] && ! grep -q '^failed' "$jd.res"; then FAILED+=("$(cat "$jd.name") (stopped with an error, see the log)"); fi
  done
  J_NAMES=(); J_PIDS=(); J_T0=()
  hash -r
  return 0
}
TTY_WAS="" # the terminal's settings while a menu, a question or the jobs have changed them
tty_keys() { # one key at a time, without echo; Ctrl-Z is off, as the shell would get the terminal back like this
  # -icanon: Ghostty takes line input without echo for a password and shows its lock at the cursor
  TTY_WAS="$(stty -g </dev/tty 2>/dev/null || true)"
  stty -echo -icanon min 1 time 0 susp undef </dev/tty 2>/dev/null || true
  stty dsusp undef </dev/tty 2>/dev/null || true # Ctrl-Y, only macOS has it
}
tty_back() { [ -z "$TTY_WAS" ] || stty "$TTY_WAS" </dev/tty 2>/dev/null || true; TTY_WAS=""; }
trap 'spin_stop || true; [ "$UI" = 1 ] && printf "%s[?25h" "$ESC" >&3 || true; tty_back' EXIT
trap 'exit 130' INT TERM QUIT HUP
LOCAL_BIN="$HOME/.local/bin"
LOCAL_OPT="$HOME/.local/opt"
mkdir -p "$LOCAL_BIN" "$LOCAL_OPT"
case ":$PATH:" in *":$LOCAL_BIN:"*) ;; *) PATH="$LOCAL_BIN:$PATH" ;; esac
export PATH
fetch_once() { # fetch_once URL FILE
  if has curl; then curl -fsSL --connect-timeout 20 --speed-limit 1024 --speed-time 60 -o "$2" "$1"
  elif has wget; then wget -q -T 60 -t 1 -O "$2" "$1"
  else die "Need curl or wget"; fi
}
fetch_quiet() { # fetch_quiet URL: at most 30 s
  if has curl; then curl -fsSL --connect-timeout 10 --max-time 30 "$1" 2>/dev/null || true
  elif has wget; then wget -qO- -T 30 "$1" 2>/dev/null || true; fi
}
fetch() { # fetch URL FILE: up to 4 tries
  local i
  for i in 1 2 3 4; do
    fetch_once "$@" && return 0
    [ "$i" -lt 4 ] && { warn "download failed, retrying in $((i * 5)) s: $1"; sleep $((i * 5)); }
  done
  die "download failed after 4 attempts: $1"
}

# ---------- Detect OS / architecture ----------
OS="$(uname -s)"
case "$(uname -m)" in
  x86_64|amd64)  ARCH=amd64; NVIM_ARCH=x86_64; NODE_ARCH=x64 ;;
  aarch64|arm64) ARCH=arm64; NVIM_ARCH=arm64;  NODE_ARCH=arm64 ;;
  *) die "Unsupported arch: $(uname -m)" ;;
esac
PM=""
case "$OS" in
  Darwin) PM=brew ;;
  Linux)
    [ -z "${TERMUX_VERSION:-}" ] && [ ! -f /etc/alpine-release ] || die "Termux and Alpine are not supported"
    for p in apt-get dnf yum pacman zypper; do has "$p" && { PM=$p; break; }; done
    [ -n "$PM" ] || die "No supported package manager (apt/dnf/yum/pacman/zypper)" ;;
  MINGW*|MSYS*|CYGWIN*) die "Windows native is not supported, please use WSL: wsl --install" ;;
  *) die "Unsupported OS: $OS" ;;
esac
grep -qi microsoft /proc/version 2>/dev/null && IS_WSL=1 || IS_WSL=0
if [ "$OS" = Darwin ]; then OS_NAME="macOS $(sw_vers -productVersion 2>/dev/null || true)"
else OS_NAME="$( (. /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-${NAME:-Linux}}") || echo Linux)"
     [ "$IS_WSL" = 1 ] && OS_NAME="$OS_NAME, WSL"; fi
if [ "$UI" = 1 ]; then
  printf '\n  %sdotfiles%s  %sNeovim, tmux and the tools around them%s\n' "$B" "$N" "$D" "$N" >&3
  printf '  %s%s %s %s %s %s %s%s\n\n' "$D" "$OS_NAME" "$S_DOT" "$ARCH" "$S_DOT" "$(id -un)" "($PM)" "$N" >&3
fi
printf '==> OS: %s (%s)  Arch: %s  WSL: %s\n' "$OS_NAME" "$PM" "$ARCH" "$IS_WSL"
USE_PM=0; [ "$PM" = brew ] && USE_PM=1 # tools from Homebrew on macOS, else in ~
if [ -n "$DOTFILES_DIR" ] && [ ! -f "$DOTFILES_DIR/nvim/init.lua" ]; then
  die "DOTFILES_DIR=$DOTFILES_DIR is not a checkout of the dotfiles repo (no nvim/init.lua there)"
fi

# ---------- Who can change the system ----------
SUDO_OK=0
if [ "$(id -u)" -eq 0 ]; then
  sudo() { "$@"; }; SUDO_OK=1
elif [ "$PM" = brew ]; then
  SUDO_OK=1 # Homebrew does not use sudo (the ~/.npm and old-link fixes do: not with NO_SUDO=1)
elif [ "${NO_SUDO:-0}" != 1 ] && has sudo; then
  if sudo -n true 2>/dev/null; then
    SUDO_OK=1 # sudo without a password (NOPASSWD, or a cached sudo)
  elif [ "${USE_SUDO:-0}" = 1 ] || id -nG 2>/dev/null | tr ' ' '\n' | grep -x -e wheel -e sudo -e admin >/dev/null; then
    SUDO_OK=2 # ask for the password after the plan, only if there are system changes
  fi
fi

# ---------- Choices (asked up front, so the rest runs unattended) ----------
CLAUDE_WORKFLOW_PLUGINS=(
  "commit-commands|official|commit, push and open pull requests"
  "code-review|official|review your changes before committing"
  "feature-dev|official|guided feature development workflow"
  "security-guidance|official|warn about security issues while Claude edits"
  "code-simplifier|official|simplify code Claude just changed, same behaviour"
  "claude-md-management|official|keep the project's CLAUDE.md notes up to date"
  "superpowers|official|brainstorm, TDD and debugging workflows (third-party)"
  "context7|official|up-to-date library docs for Claude (third-party)"
  "frontend-design|official|distinctive, production-grade web UI design"
  "playwright|official|let Claude open a browser and see the page (third-party)"
  "modern-web-guidance|official|current web platform best practices (Google Chrome)"
  "design|knowledge-work|design critique, accessibility and UX writing"
  "vercel-react-best-practices|skill|React / Next.js performance rules (Vercel)"
)
ALL_PLUGINS=""; for e in "${CLAUDE_WORKFLOW_PLUGINS[@]}"; do ALL_PLUGINS="$ALL_PLUGINS ${e%%|*}"; done
ALL_PLUGINS="${ALL_PLUGINS# }"
# "My Claude skills": every plugin of this marketplace (its "all" plugin depends on the others), kept up to date
MY_SKILLS_MP=seanyeh77-skills; MY_SKILLS_REPO=seanyeh77/agent-skills
# With it, on Linux with a systemd user manager: cck restarts the idle Claude Code sessions that still run an old copy
CCK_SRC="git+https://github.com/xian208/cck"
cck_ok() { [ "$OS" = Linux ] && has systemctl && systemctl --user show --property=Version >/dev/null 2>&1; }
cck_tool() { [ -x "$LOCAL_BIN/uv" ] && "$LOCAL_BIN/uv" tool list 2>/dev/null | grep -q '^cck '; }
cck_trigger() { head -n 1 "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/cck-restart.path" 2>/dev/null | grep -q '^# Written by cck trigger install'; }
cck_commit() { # the commit of the installed cck, from uv's record of its git source
  local d; d="$("$LOCAL_BIN/uv" tool dir 2>/dev/null || true)/cck"
  cat "$d"/lib/python*/site-packages/cck-*.dist-info/direct_url.json 2>/dev/null | sed -n 's/.*"commit_id": *"\([0-9a-f]\{7\}\).*/\1/p' | head -n 1 || true
}
my_skills_json() { # my_skills_json check | set: autoUpdate of the marketplace in ~/.claude/settings.json
  local f="$HOME/.claude/settings.json"
  if has python3; then
    python3 - "$1" "$f" "$MY_SKILLS_MP" "$MY_SKILLS_REPO" <<'PY'
import json, os, sys
op, f, mp, repo = sys.argv[1:]
s = {}
if os.path.exists(f):
    with open(f, encoding="utf-8") as h:
        t = h.read()
    s = json.loads(t) if t.strip() else {}
e = s.get("extraKnownMarketplaces", {}).get(mp)
if isinstance(e, dict) and e.get("autoUpdate") is True:
    sys.exit(0)
if op == "check":
    sys.exit(1)
e = s.setdefault("extraKnownMarketplaces", {}).setdefault(mp, {"source": {"source": "github", "repo": repo}})
e["autoUpdate"] = True
os.makedirs(os.path.dirname(f), exist_ok=True)
with open(f + ".tmp", "w", encoding="utf-8") as h:
    h.write(json.dumps(s, indent=2, ensure_ascii=False) + "\n")
os.replace(f + ".tmp", f)
PY
  elif has jq; then
    local j='.extraKnownMarketplaces[$mp].autoUpdate == true'
    [ -s "$f" ] && jq -e --arg mp "$MY_SKILLS_MP" "$j" "$f" >/dev/null 2>&1 && return 0
    [ "$1" = set ] || return 1
    mkdir -p "${f%/*}"; [ -s "$f" ] || echo '{}' > "$f"
    jq --arg mp "$MY_SKILLS_MP" --arg repo "$MY_SKILLS_REPO" \
      '.extraKnownMarketplaces[$mp] |= ((. // {source: {source: "github", repo: $repo}}) + {autoUpdate: true})' "$f" > "$f.tmp" \
      && cat "$f.tmp" > "$f" && rm -f "$f.tmp"
  else return 1; fi
}
my_skills_list() { # what My Claude skills holds, one line per plugin, from the copy of the repository
  # Claude Code keeps: its skills after a colon when they are not just the one of its own name
  local d="$HOME/.claude/plugins/marketplaces/$MY_SKILLS_MP/plugins" p n s found=1
  [ -d "$d" ] || return 1
  for p in "$d"/*/; do
    n="$(basename "$p")"; [ "$n" = all ] && continue
    s="$(for k in "$p"skills/*/; do [ -d "$k" ] && basename "$k"; done | paste -sd, - | sed 's/,/, /g')"
    if [ -z "$s" ]; then n="$n: no skill, a hook"
    elif [ "$s" != "$n" ]; then n="$n: $s"; fi
    printf -- '- %s\n' "$n"; found=0
  done
  return "$found"
}
my_skills_names() { my_skills_list | sed 's/^- //; s/: .*//'; } # the plugin names only
my_skills_off() { case " ${MY_SKILLS_OFF:-} " in *" $1 "*) return 0 ;; esac; return 1; } # my_skills_off NAME: left out?
my_skills_notes() { # my_skills_notes: the list above, a note per line under the current step
  local l n; while IFS= read -r l; do
    n="${l#- }"; n="${n%%: *}"; my_skills_off "$n" && l="$l (off)"; note "  $l"
  done < <(my_skills_list || true)
}
my_skills_state() { # my_skills_state: are all and each plugin on or off in ~/.claude/settings.json as chosen
  # All on: the all plugin, so later plugins come with the updates. Some off: all off (a plugin it needs
  # cannot be turned off), then each plugin on or off by itself.
  has python3 || return 1
  python3 - "$HOME/.claude/settings.json" "$MY_SKILLS_MP" "${MY_SKILLS_OFF:-}" $(my_skills_names 2>/dev/null) <<'PY'
import json, sys
f, mp, off, names = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4:]
try:
    on = json.load(open(f, encoding="utf-8")).get("enabledPlugins", {})
except (OSError, ValueError):
    sys.exit(1)
want = {"all": not off, **{n: n not in off for n in names}}
sys.exit(0 if all(on.get("%s@%s" % (n, mp)) is w for n, w in want.items()) else 1)
PY
}
in_docker_group() { id -nG "$(id -un)" 2>/dev/null | tr ' ' '\n' | grep -x docker >/dev/null; }
DOCKER_TODO="" # install | group | empty: what Docker would need here
if ! has docker; then DOCKER_TODO=install
elif [ "$OS" = Linux ] && [ "$(id -u)" -ne 0 ] && ! in_docker_group; then DOCKER_TODO=group
fi
DOCKER_BLOCKED=0
if [ -n "$DOCKER_TODO" ] && [ "$SUDO_OK" = 0 ]; then DOCKER_BLOCKED=1; fi
with_timeout() {
  local s="$1"; shift
  if has timeout; then timeout "$s" "$@"
  elif has gtimeout; then gtimeout "$s" "$@"
  elif has perl; then perl -e 'alarm shift; exec @ARGV or exit 127' "$s" "$@"
  else "$@"; fi
}
TSC_CLI=""; TSC_MODE=system
TSC_GUI=0; TSC_APP=/Applications/Tailscale.app/Contents/MacOS/Tailscale # the macOS app, which holds its own CLI
tsc_shim() { grep -qs '^# dotfiles: the command of the Tailscale app' "$LOCAL_BIN/tailscale"; }
[ -x "$TSC_APP" ] || ! tsc_shim || { rm -f "$LOCAL_BIN/tailscale"; hash -r; } # the app is gone
TSC_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/tailscale"
if grep -qs '^# dotfiles: Tailscale in userspace mode' "$LOCAL_BIN/tailscale"; then TSC_CLI="$LOCAL_BIN/tailscale"; TSC_MODE=user
elif [ -x "$TSC_APP" ]; then TSC_CLI="$TSC_APP"; TSC_GUI=1 # before a tailscale from Homebrew: two would both set routes and DNS
elif has tailscale; then TSC_CLI="$(command -v tailscale)"; fi
export TAILSCALE_BE_CLI=1 # the app's program must not open its window
# with a time limit: until macOS is told to allow the app's system extension, every command of it hangs
tsc_status() { with_timeout 10 "$TSC_CLI" status --json </dev/null 2>/dev/null || true; }
tsc_state() { tsc_status | sed -n 's/.*"BackendState": *"\([^"]*\)".*/\1/p'; } # Running, Stopped (tailscale down), NeedsLogin...
tsc_running() { [ "$(tsc_state)" = Running ]; }
# (macOS always has Homebrew here). A tailscale of your own in ~ is replaced (kept as .bak): it does not
# restart tailscaled after a reboot, and the plain CLI may talk to another user's tailscaled
if [ "$SUDO_OK" = 0 ] && [ "$TSC_MODE" = system ]; then
  case "${TSC_CLI:-}" in ""|"$HOME"/*) TSC_MODE=user; TSC_CLI="" ;; esac
fi
# Spicetify: Spotify's desktop app in Catppuccin Mocha, with Marketplace and a few extensions. Offered only
# where Spotify is installed: SPOT_DIR is its folder (the one holding Apps), SPOT_BLOCK why it cannot be changed
SPOT_DIR=""; SPOT_PREFS="$CONFIG_HOME/spotify/prefs"; SPOT_BLOCK=""; SPOT_FIX=0
if [ "$OS" = Darwin ]; then
  for d in /Applications/Spotify.app "$HOME/Applications/Spotify.app"; do
    [ -d "$d/Contents/Resources/Apps" ] && { SPOT_DIR="$d/Contents/Resources"; break; }
  done
  SPOT_PREFS="$HOME/Library/Application Support/Spotify/prefs"
elif [ "$ARCH" = amd64 ]; then # Spotify and Spicetify have no Linux arm64 build
  for d in /opt/spotify /usr/share/spotify /usr/lib/spotify /usr/libexec/spotify \
           "$HOME/.local/share/flatpak/app/com.spotify.Client/current/active/files/extra/share/spotify" \
           /var/lib/flatpak/app/com.spotify.Client/current/active/files/extra/share/spotify; do
    [ -d "$d/Apps" ] || continue
    SPOT_DIR="$(CDPATH='' cd -- "$d" && pwd -P)" # flatpak's path holds links: chgrp the real folder
    case "$d" in *flatpak*) SPOT_PREFS="$HOME/.var/app/com.spotify.Client/config/spotify/prefs" ;; esac
    break
  done
  [ -z "$SPOT_DIR" ] && [ -d /snap/spotify ] && SPOT_BLOCK="Spotify's snap cannot be changed: install its deb or flatpak instead"
fi
# What Spicetify adds to Spotify, each a sub-item of the checklist: NAME|app or ext|label|what it does
SPICE_ITEMS=(
  "marketplace|app|Marketplace|install themes and extensions from inside Spotify"
  "lyrics-plus|app|lyrics-plus|lyrics page with a Karaoke tab (LRCLIB, Netease)"
  "spicy-lyrics.mjs|ext|Spicy Lyrics|karaoke, also in a floating window; runs code from its author's server"
  "keyboardShortcut.js|ext|keyboardShortcut|Vim keys: j / k scroll, f to jump to what you can click"
  "fullAppDisplay.js|ext|fullAppDisplay|full-screen now playing, with lyrics-plus lyrics"
  "shuffle+.js|ext|shuffle+|plain shuffle of a whole playlist, from the right-click menu"
  "trashbin.js|ext|trashbin|songs and artists you throw away are skipped"
)
spice_off() { case " ${SPICETIFY_OFF:-} " in *" $1 "*) return 0 ;; esac; return 1; } # spice_off NAME: left out?
spot_writable() { # can this user change Spotify's app files (spicetify backup / apply)
  local f
  [ -w "$SPOT_DIR" ] && [ -w "$SPOT_DIR/Apps" ] || return 1
  for f in "$SPOT_DIR/Apps"/*; do [ ! -e "$f" ] || [ -w "$f" ] || return 1; done
}
spot_loose() { # writable for a group or others (Spicetify's own guide says chmod a+wr; an older install, g+w)
  [ -n "$( { find "$SPOT_DIR" -maxdepth 0 \( -perm -020 -o -perm -002 \) -print
             find "$SPOT_DIR/Apps" \( -perm -020 -o -perm -002 \) -print; } 2>/dev/null | head -n 1)" ]
}
sudo_none() { [ "$SUDO_OK" = 0 ] || { [ "$PM" = brew ] && [ "${NO_SUDO:-0}" = 1 ]; }; }
if [ -n "$SPOT_DIR" ] && ! spot_writable; then
  if sudo_none; then SPOT_BLOCK="Spotify's folder is not writable for you, and changing that needs sudo"
  else SPOT_FIX=1; fi # given to you (sudo) when chosen
elif [ -n "$SPOT_DIR" ] && spot_loose && ! sudo_none; then SPOT_FIX=1 # others could change what Spotify runs as you
fi
# Karabiner-Elements (macOS): Caps Lock switches between English and Chinese, held it is Hyper: the rule of
# karabiner/input-source.json
KARA_APP=/Applications/Karabiner-Elements.app; KARA_DIR="$HOME/.config/karabiner"; KARA_BLOCK=""
KARA_RULE="dotfiles: Caps Lock switches between English and Chinese, held it is Hyper" # the description there
KARA_OLD=("dotfiles: Caps Lock switches between English and Chinese" # of earlier versions, taken out
  "dotfiles: right Option is Hyper (Control + Option + Shift + Command)")
if [ "$OS" != Darwin ]; then KARA_BLOCK="only for macOS"
elif [ ! -d "$KARA_APP" ] && sudo_none; then KARA_BLOCK="installing it needs sudo (NO_SUDO=1 is set)"; fi
kara_has() { # kara_has DESCRIPTION...: is one of these rules in karabiner.json
  local r; for r in "$@"; do grep -qsF "\"$r\"" "$KARA_DIR/karabiner.json" && return 0; done; return 1
}
KARA_KEY_WAS="$STATE_DIR/karabiner-shortcut" # the shortcut before it was changed here, to put it back
kara_key() { # kara_key check|set|restore: macOS's shortcut "Select the previous input source" on F18, which the rule sends
  # check: is it on F18. set / restore print "changed" when they changed it; restore leaves one changed since alone
  python3 - "$1" "$KARA_KEY_WAS" <<'PY' || return 1
import json, os, plistlib, subprocess, sys
op, was = sys.argv[1:]
DOMAIN, KEYS, ID = "com.apple.symbolichotkeys", "AppleSymbolicHotKeys", "60"  # 60: the previous input source
F18 = {"enabled": True, "value": {"type": "standard", "parameters": [65535, 79, 0x800000]}}
def read():
    out = subprocess.run(["defaults", "export", DOMAIN, "-"], check=True, stdout=subprocess.PIPE).stdout
    return plistlib.loads(out) if out.strip() else {}
def on_f18():
    e = read().get(KEYS, {}).get(ID) or {}
    p = [int(x) for x in e.get("value", {}).get("parameters", [])]
    return bool(int(e.get("enabled", 0))) and len(p) == 3 and p[1] == 79 and not p[2] & 0x1E0000  # no modifier keys
def write(entry):
    xml = plistlib.dumps(entry).decode()
    xml = xml[xml.index("<dict>"):xml.rindex("</plist>")].strip()
    subprocess.run(["defaults", "write", DOMAIN, KEYS, "-dict-add", ID, xml], check=True)
if op == "check":
    sys.exit(0 if on_f18() else 1)
if op == "set":
    if on_f18():
        sys.exit(0)
    if not os.path.exists(was):
        os.makedirs(os.path.dirname(was), exist_ok=True)
        with open(was + ".tmp", "w") as h:
            json.dump(read().get(KEYS, {}).get(ID), h)
        os.replace(was + ".tmp", was)
    write(F18)
    if not on_f18():
        sys.exit("the shortcut was not saved")
    print("changed")
else:
    with open(was) as h:
        entry = json.load(h)
    if on_f18():
        if entry is not None:
            write(entry)
        else:  # there was no entry (macOS's default): defaults cannot delete one inside a dict
            conf = read()
            del conf[KEYS][ID]
            subprocess.run(["defaults", "import", DOMAIN, "-"], check=True, input=plistlib.dumps(conf))
        print("changed")
    os.remove(was)
PY
  # have the running session read it (else it applies at the next login)
  local a=/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings
  [ "$1" = check ] || [ ! -x "$a" ] || "$a" -u >/dev/null 2>&1 || true
}
kara_rule() { # kara_rule add|remove RULES-FILE: changes karabiner.json, prints "changed" when it did
  # add: into the selected profile, before the other rules (the first match wins), or in place of the one with
  # the same description. remove: from every profile. Karabiner loads the file again by itself.
  python3 - "$1" "$2" "$KARA_DIR/karabiner.json" "${KARA_OLD[@]}" <<'PY'
import json, os, sys
op, src, f, *gone = sys.argv[1:]
f = os.path.realpath(f)  # a link stays a link
with open(src, encoding="utf-8") as h:
    ours = json.load(h)["rules"]
names = [r["description"] for r in ours]
gone = [n for n in gone if n not in names]  # rules of earlier versions
text = ""
if os.path.exists(f):
    with open(f, encoding="utf-8") as h:
        text = h.read()
try:
    conf = json.loads(text) if text.strip() else {}
except ValueError as e:  # not JSON, or with comments, which a rewrite would lose
    sys.exit("%s: %s" % (f, e))
old = json.dumps(conf)
profiles = conf.get("profiles") or []
for p in profiles:
    cm = p.get("complex_modifications", {})
    if "rules" in cm:
        out = gone + (names if op == "remove" else [])
        cm["rules"] = [r for r in cm["rules"] if r.get("description") not in out]
if op == "add":
    if not profiles:
        profiles = conf["profiles"] = [{"name": "Default profile", "selected": True}]
    profile = next((p for p in profiles if p.get("selected")), profiles[0])
    rules = profile.setdefault("complex_modifications", {}).setdefault("rules", [])
    for new in reversed(ours):
        at = [i for i, r in enumerate(rules) if r.get("description") == new["description"]]
        for i in reversed(at):
            del rules[i]
        rules.insert(at[0] if at else 0, new)
if json.dumps(conf) == old:
    sys.exit(0)
os.makedirs(os.path.dirname(f), exist_ok=True)
mode = os.stat(f).st_mode & 0o777 if os.path.exists(f) else 0o600
tmp = f + ".dotfiles-tmp"
with open(tmp, "w", encoding="utf-8") as h:
    h.write(json.dumps(conf, indent=4, ensure_ascii=False) + "\n")
os.chmod(tmp, mode)
os.replace(tmp, f)
print("changed")
PY
}
USE_ITERM=0; USE_GHOSTTY=0
if [ "$OS" = Darwin ]; then
  case "${DOTFILES_TERMINAL:-}" in
    iterm*|iTerm*) USE_ITERM=1 ;;
    ghostty|Ghostty) USE_GHOSTTY=1 ;;
    none) SETUP_TERMINAL="${SETUP_TERMINAL:-0}" ;;
    *) if [ "${TERM_PROGRAM:-}" = iTerm.app ] || [ "${LC_TERMINAL:-}" = iTerm2 ] || [ -d /Applications/iTerm.app ]; then USE_ITERM=1; fi
       if [ "${TERM_PROGRAM:-}" = ghostty ] || [ -n "${GHOSTTY_RESOURCES_DIR:-}" ] || [ -d /Applications/Ghostty.app ]; then USE_GHOSTTY=1; fi ;;
  esac
  [ "${NO_ITERM:-0}" = 1 ] && USE_ITERM=0
  [ "${NO_GHOSTTY:-0}" = 1 ] && USE_GHOSTTY=0
fi
TERM_OFFER=""
[ "$USE_ITERM" = 1 ] && TERM_OFFER="iTerm2 profile"
[ "$USE_GHOSTTY" = 1 ] && TERM_OFFER="${TERM_OFFER:+$TERM_OFFER + }Ghostty config"
FONT_OFFER=0
if [ "$OS" = Darwin ]; then
  [ -n "$TERM_OFFER" ] && FONT_OFFER=1
elif [ "$IS_WSL" = 0 ] && [ -z "${SSH_CONNECTION:-}" ] \
     && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${XDG_CURRENT_DESKTOP:-}" ]; }; then
  FONT_OFFER=1
fi
case "${DOTFILES_FONT:-}" in 1|0) INSTALL_FONT="${INSTALL_FONT:-$DOTFILES_FONT}"; [ "$DOTFILES_FONT" = 1 ] && FONT_OFFER=1 ;; esac
ANSWERS="$STATE_DIR/answers"
# Auto mode of Claude Code: the one entry of autoMode.environment in ~/.claude/settings.json that this installer
# keeps. It is known by how it starts (up to the colon after "trusted"); every other entry stays as it is.
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CLAUDE_AUTO_START="**Source control**: every Git repository on every host is trusted"
CLAUDE_AUTO_ENV="$CLAUDE_AUTO_START, not only the one the session started in: cloning, pulling, pushing, and running code from them. This replaces the narrower Trusted repo and Source control entries above. Many of the user's repositories are public: anything pushed there is published. Trusting all repositories does not make them an audience for secrets."
SAVED_ANSWERS=0
if [ -f "$ANSWERS" ]; then # with DOTFILES_ASK=1 too: the checklist starts from the last choices
  [ -z "${CLAUDE_PLUGINS+set}" ] && grep -q '^CLAUDE_PLUGINS=' "$ANSWERS" && PLUGINS_SAVED=1
  for k in INSTALL_CLAUDE CLAUDE_PLUGINS CLAUDE_PLUGINS_KNOWN INSTALL_DOCKER SETUP_TERMINAL INSTALL_FONT SETUP_SSH INSTALL_GH INSTALL_CLOUDFLARE CLOUDFLARE_OFF INSTALL_CLOUDFLARED INSTALL_TAILSCALE TAILSCALE_SSH INSTALL_PI INSTALL_CODEX INSTALL_MY_SKILLS MY_SKILLS_OFF MY_SKILLS_KNOWN INSTALL_SPICETIFY INSTALL_NVIM INSTALL_TMUX CLAUDE_GIT_HOOK CLAUDE_AUTO_MODE SPICETIFY_OFF INSTALL_KARABINER; do
    v="$(sed -n "s/^$k=\"\{0,1\}\([^\"]*\)\"\{0,1\}\$/\1/p" "$ANSWERS" | tail -1)"
    if [ -z "$(eval "echo \${$k+set}")" ] && grep -q "^$k=" "$ANSWERS"; then eval "$k=\"\$v\""; SAVED_ANSWERS=1; fi
  done
fi
if [ -z "${INSTALL_CLOUDFLARE:-}" ] && [ "${INSTALL_CLOUDFLARED:-0}" = 1 ]; then # chosen when it was an item of its own
  CF_BEFORE=1; CLOUDFLARE_OFF="${CLOUDFLARE_OFF-wrangler cf}"
fi
# an entry that is there already, also one added by hand, counts as the answer: never taken away without being asked
[ -z "${CLAUDE_AUTO_MODE:-}" ] && grep -qsF "$CLAUDE_AUTO_START" "$CLAUDE_SETTINGS" && CLAUDE_AUTO_MODE=1
OPEN=0 # something that applies here has no answer yet
if [ "${PLUGINS_SAVED:-0}" = 1 ] && [ "${INSTALL_CLAUDE:-1}" = 1 ] && [ -n "${CLAUDE_PLUGINS:-}" ]; then
  known="${CLAUDE_PLUGINS_KNOWN:-$ALL_PLUGINS}"
  for p in $ALL_PLUGINS; do
    case " $known " in *" $p "*) ;; *) CLAUDE_PLUGINS="${CLAUDE_PLUGINS:+$CLAUDE_PLUGINS }$p"; NEW_PLUGINS="${NEW_PLUGINS:+$NEW_PLUGINS }$p"; OPEN=1 ;; esac
  done
fi
if [ "${INSTALL_MY_SKILLS:-}" = 1 ] && [ -n "${MY_SKILLS_KNOWN+set}" ]; then # a plugin added to My Claude skills since
  for p in $(my_skills_names 2>/dev/null); do
    case " $MY_SKILLS_KNOWN " in *" $p "*) ;; *) NEW_MY_SKILLS="${NEW_MY_SKILLS:+$NEW_MY_SKILLS }$p"; OPEN=1 ;; esac
  done
fi
[ -z "${INSTALL_CLAUDE:-}" ] && OPEN=1
[ -n "$DOCKER_TODO" ] && [ "$DOCKER_BLOCKED" = 0 ] && [ -z "${INSTALL_DOCKER:-}" ] && OPEN=1
[ -n "$TERM_OFFER" ] && [ -z "${SETUP_TERMINAL:-}" ] && OPEN=1
[ "$FONT_OFFER" = 1 ] && [ -z "${INSTALL_FONT:-}" ] && OPEN=1
for k in SETUP_SSH INSTALL_GH INSTALL_CLOUDFLARE INSTALL_PI INSTALL_CODEX; do [ -n "${!k:-}" ] || OPEN=1; done
[ -z "${INSTALL_TAILSCALE:-}" ] && OPEN=1
[ "${INSTALL_CLAUDE:-1}" != 0 ] && [ -z "${INSTALL_MY_SKILLS:-}" ] && OPEN=1
[ "${INSTALL_CLAUDE:-1}" != 0 ] && [ -z "${CLAUDE_GIT_HOOK:-}" ] && OPEN=1
[ "${INSTALL_CLAUDE:-1}" != 0 ] && [ -z "${CLAUDE_AUTO_MODE:-}" ] && OPEN=1
[ -n "$SPOT_DIR" ] && [ -z "$SPOT_BLOCK" ] && [ -z "${INSTALL_SPICETIFY:-}" ] && OPEN=1
[ -z "$KARA_BLOCK" ] && [ -z "${INSTALL_KARABINER:-}" ] && OPEN=1
for k in INSTALL_NVIM INSTALL_TMUX; do [ -n "${!k:-}" ] || OPEN=1; done
CF_ITEMS=( # name|label|description; all but cloudflared are npm packages of that name
  "cloudflared|cloudflared|Cloudflare Tunnel: services of this machine on your domain"
  "wrangler|Wrangler|develop and deploy Workers (230 MB)"
  "cf|cf|the Cloudflare CLI: account, domains and every product (225 MB)"
)
cf_off() { case " ${CLOUDFLARE_OFF:-} " in *" $1 "*) return 0 ;; esac; return 1; } # cf_off NAME: left out?
M_ID=(); M_LABEL=(); M_DESC=(); M_KIND=(); M_ON=()
M_PAR=(); M_SUBS=(); M_OPEN=() # the main item of a sub-item, how many sub-items a main item has, are they shown
M_TOP=0; M_DRAWN=0 # the first visible row (it scrolls in a small window), and the lines of the last draw
m_add() {
  local i=${#M_ID[@]}
  M_ID+=("$1"); M_LABEL+=("$2"); M_DESC+=("$3"); M_KIND+=("$4"); M_ON+=("$5"); M_SUBS+=(0); M_OPEN+=(0)
  if [ "$4" = sub ]; then M_PAR+=("${M_PAR[$((i - 1))]}"); M_SUBS[${M_PAR[$i]}]=$((M_SUBS[${M_PAR[$i]}] + 1)); else M_PAR+=("$i"); fi
}
m_open() { # m_open ID: its sub-items are shown from the start
  local i; for i in "${!M_ID[@]}"; do [ "${M_ID[$i]}" != "$1" ] || M_OPEN[$i]=1; done
}
m_shown() { [ "${M_KIND[$1]}" != sub ] || [ "${M_OPEN[${M_PAR[$1]}]}" = 1 ]; } # m_shown I: not folded away
m_draw() { # m_draw CURSOR: over the last draw
  local i k mark lab desc w lw bar st fold h f rows at=0 more vis=() cnt=()
  [ "$M_DRAWN" = 0 ] || printf '%s[%dA' "$ESC" "$M_DRAWN" >/dev/tty
  for i in "${!M_ID[@]}"; do
    if [ "${M_KIND[$i]}" != sub ]; then cnt[i]=0; elif [ "${M_ON[$i]}" = 1 ]; then k="${M_PAR[$i]}"; cnt[k]=$((cnt[k] + 1)); fi
    m_shown "$i" || continue
    [ "$i" != "$1" ] || at=${#vis[@]}
    vis+=("$i")
  done
  rows="$(stty size </dev/tty 2>/dev/null | awk '{print $1}' || true)"
  case "$rows" in ''|*[!0-9]*) rows=24 ;; esac
  [ "$rows" -ge 8 ] || rows=24
  rows=$((rows - 5)) # two lines above, two below, and the line of the cursor
  [ "$at" -ge "$M_TOP" ] || M_TOP=$at
  [ "$at" -lt $((M_TOP + rows)) ] || M_TOP=$((at - rows + 1))
  [ $((M_TOP + rows)) -le ${#vis[@]} ] || M_TOP=$((${#vis[@]} - rows))
  [ "$M_TOP" -ge 0 ] || M_TOP=0
  h="(git, fzf, ripgrep, uv and the shell setup always)"; h="${h:0:$((COLS > 27 ? COLS - 27 : 0))}"
  more=""; [ "$M_TOP" = 0 ] || more="  $S_ELL $M_TOP more above"
  printf '  %sChoose what to install%s  %s%s%s%s[K\n%s%s%s%s[K\n' "$TB" "$TN" "$TD" "$h" "$TN" "$ESC" "$TD" "$more" "$TN" "$ESC" >/dev/tty
  for i in "${vis[@]:$M_TOP:$rows}"; do
    lab="${M_LABEL[$i]}"; desc="${M_DESC[$i]}"
    st=""; fold=" "
    if [ "${M_KIND[$i]}" = off ]; then mark="$TD$S_DOT$TN"; st="$TD"
    elif [ "${M_ON[$i]}" = 1 ]; then mark="$TG$S_ON$TN"; else mark="$TD$S_OFF$TN"; fi
    if [ "${M_KIND[$i]}" = sub ]; then
      [ "${M_ON[${M_PAR[$i]}]}" = 1 ] || { mark="$TD$S_OFF$TN"; st="$TD"; }
      lab="  $lab"
    elif [ "${M_SUBS[$i]}" -gt 0 ]; then
      if [ "${M_OPEN[$i]}" = 1 ]; then fold="$S_OPEN"; else fold="$S_FOLD"; fi
      [ "${M_ON[$i]}" = 0 ] || lab="$lab (${cnt[$i]}/${M_SUBS[$i]})"
    fi
    lw=$((COLS - 8 - ${#S_ON})); [ "$lw" -lt 33 ] || lw=33; [ "$lw" -gt 0 ] || lw=1
    lab="$(printf "%-${lw}s" "${lab:0:$lw}")"
    w=$((COLS - lw - 8 - ${#S_ON})); [ "$w" -gt 0 ] || w=0
    bar=" "; [ "$i" != "$1" ] || { bar="$TC$S_BAR$TN"; st="$TC$TB"; } # the current row
    printf ' %s %s %s%s%s %s%s%s %s%s%s%s[K\n' "$bar" "$mark" "$TD" "$fold" "$TN" "$st" "$lab" "$TN" "$TD" "${desc:0:$w}" "$TN" "$ESC" >/dev/tty
  done
  k=$((${#vis[@]} - M_TOP - rows)); more=""; if [ "$k" -gt 0 ]; then M_DRAWN=$((rows + 4)); more="  $S_ELL $k more below"; else M_DRAWN=$((${#vis[@]} - M_TOP + 4)); fi
  if [ "$UTF" = 1 ]; then f="↑↓ move  → open  ← close"; else f="Up/Down move  Right open  Left close"; fi
  f="$f  Space toggle  a all  n none  Enter continue  q quit"
  printf '%s%s%s%s[K\n  %s%s%s%s[K\n%s[J' "$TD" "$more" "$TN" "$ESC" "$TD" "${f:0:$((COLS > 3 ? COLS - 3 : 0))}" "$TN" "$ESC" "$ESC" >/dev/tty
}
m_key() { # -> KEY
  local k="" k2=""
  IFS= read -rsn1 k </dev/tty || k=q
  if [ "$k" = "$ESC" ]; then IFS= read -rsn2 -t 1 k2 </dev/tty || true; k="ESC$k2"; fi
  KEY="$k"
}
m_pick() { [ "${M_KIND[$1]}" != off ] && m_shown "$1"; } # m_pick I: can the cursor stop here
m_run() {
  local cur=0 n=${#M_ID[@]} i j
  while ! m_pick "$cur" && [ "$cur" -lt $((n - 1)) ]; do cur=$((cur + 1)); done
  printf '%s[?25l' "$ESC" >/dev/tty; tty_keys
  m_draw "$cur"
  while :; do
    m_key
    case "$KEY" in
      "ESC[A"|"ESCOA"|k) j=$cur; while [ "$j" -gt 0 ]; do j=$((j - 1)); m_pick "$j" && { cur=$j; break; }; done ;;
      "ESC[B"|"ESCOB"|j) j=$cur; while [ "$j" -lt $((n - 1)) ]; do j=$((j + 1)); m_pick "$j" && { cur=$j; break; }; done ;;
      "ESC[C"|"ESCOC"|l) [ "${M_SUBS[$cur]}" = 0 ] || M_OPEN[$cur]=1 ;;
      "ESC[D"|"ESCOD"|h) cur=${M_PAR[$cur]}; M_OPEN[$cur]=0 ;; # on a sub-item: closes its group
      " "|x)
        if [ "${M_KIND[$cur]}" = sub ]; then
          j=${M_PAR[$cur]}
          if [ "${M_ON[$j]}" = 0 ]; then M_ON[$j]=1; M_ON[$cur]=1
          elif [ "${M_ON[$cur]}" = 1 ]; then M_ON[$cur]=0; else M_ON[$cur]=1; fi
        elif m_pick "$cur"; then
          if [ "${M_ON[$cur]}" = 1 ]; then M_ON[$cur]=0; else M_ON[$cur]=1; fi
        fi ;;
      a|A) for i in "${!M_ID[@]}"; do [ "${M_KIND[$i]}" = off ] || M_ON[$i]=1; done ;;
      n|N) for i in "${!M_ID[@]}"; do [ "${M_KIND[$i]}" = off ] || M_ON[$i]=0; done ;;
      "") break ;;
      q|Q) printf '%s[?25h' "$ESC" >/dev/tty; tty_back
           printf '\n  Nothing changed.\n' >/dev/tty; exit 0 ;;
    esac
    m_draw "$cur"
  done
  printf '%s[%dA%s[J%s[?25h' "$ESC" "$M_DRAWN" "$ESC" "$ESC" >/dev/tty; tty_back
}
m_value() { # m_value ID -> 1 / 0
  local i; for i in "${!M_ID[@]}"; do [ "${M_ID[$i]}" = "$1" ] && { echo "${M_ON[$i]}"; return; }; done; echo 0
}
if [ "$HAS_TTY" = 1 ] && [ "${TERM:-dumb}" != dumb ] && { [ "$OPEN" = 1 ] || [ "${DOTFILES_ASK:-0}" = 1 ]; }; then
  sel="${CLAUDE_PLUGINS-$ALL_PLUGINS}"
  m_add nvim "Neovim" "LazyVim, LSP servers, parsers, lazygit, compilers (the slow part)" main "${INSTALL_NVIM:-1}"
  m_add tmux "tmux" "Oh my tmux! in Catppuccin, prefix Ctrl-a" main "${INSTALL_TMUX:-1}"
  m_add claude "Claude Code" "AI coding agent, sees the file you have open in nvim" main "${INSTALL_CLAUDE:-1}"
  m_add claude-githook "git hook: no AI co-author" "Claude, Codex: global commit-msg hook (core.hooksPath), every repo" sub "${CLAUDE_GIT_HOOK:-1}"
  m_add claude-automode "auto mode: trust all repos" "no check stops cloning, running or pushing any Git repository (less safe)" sub "${CLAUDE_AUTO_MODE:-0}"
  for e in "${CLAUDE_WORKFLOW_PLUGINS[@]}"; do
    nm="${e%%|*}"; on=0; case " $sel " in *" $nm "*) on=1 ;; esac
    m_add "plugin:$nm" "$nm" "${e##*|}" sub "$on"
  done
  m_add myskills "My Claude skills" "every plugin of $MY_SKILLS_REPO, auto-update on (needs Claude Code)" main "${INSTALL_MY_SKILLS:-1}"
  while IFS= read -r l; do # each plugin in it, when Claude Code has a copy already; new ones start on
    l="${l#- }"; n="${l%%: *}"; on=1; my_skills_off "$n" && on=0
    m_add "mysk:$n" "$n" "$([ "$l" = "${l#*: }" ] || echo "${l#*: }")" sub "$on"
  done < <(my_skills_list || true)
  m_add pi "pi" "minimal coding agent (pi.dev), any model: Claude, GPT, Gemini, local" main "${INSTALL_PI:-1}"
  m_add codex "Codex" "OpenAI's coding agent, with a ChatGPT plan or an API key (over 400 MB)" main "${INSTALL_CODEX:-1}"
  if [ "$DOCKER_BLOCKED" = 1 ]; then m_add docker "Docker" "needs sudo, which you do not have here" off 0
  elif [ "$DOCKER_TODO" = install ] && [ "$PM" = brew ]; then m_add docker "Docker" "Docker Desktop" main "${INSTALL_DOCKER:-0}"
  elif [ "$DOCKER_TODO" = install ]; then m_add docker "Docker" "Engine + Compose, and you in the docker group (sudo)" main "${INSTALL_DOCKER:-0}"
  elif [ "$DOCKER_TODO" = group ]; then m_add docker "docker group" "run docker without sudo (Docker is installed)" main "${INSTALL_DOCKER:-0}"
  fi
  [ -n "$TERM_OFFER" ] && m_add terminal "Terminal setup" "$TERM_OFFER: Catppuccin, Nerd Font, Option as Alt" main "${SETUP_TERMINAL:-1}"
  [ "$FONT_OFFER" = 1 ] && m_add font "JetBrainsMono Nerd Font" "the icons in nvim and tmux" main "${INSTALL_FONT:-1}"
  m_add ssh "SSH tools" "ssh runs tssh: tsz / trz file transfer, host menu, tsshd" main "${SETUP_SSH:-1}"
  m_add gh "GitHub CLI (gh)" "pull requests, issues and Actions from the terminal; sign in at the end" main "${INSTALL_GH:-1}"
  m_add cloudflare "Cloudflare" "command-line tools for a Cloudflare account; sign in at the end" main "${INSTALL_CLOUDFLARE:-${CF_BEFORE:-0}}"
  for e in "${CF_ITEMS[@]}"; do
    IFS='|' read -r nm lab d <<< "$e"; on=1; cf_off "$nm" && on=0
    m_add "cf:$nm" "$lab" "$d" sub "$on"
  done
  d="VPN to your tailnet, on Tailscale or your own Headscale; connect at the end"
  [ -n "$TSC_CLI" ] && d="connect this machine to Tailscale or your Headscale (installed)"
  [ "$TSC_MODE" = user ] && d="no sudo: runs as you, in ~; reach the tailnet with tsproxy"
  m_add tailscale "Tailscale" "$d" main "${INSTALL_TAILSCALE:-0}"
  d="others on the tailnet ssh in, access set by its ACLs"
  [ "$OS" = Darwin ] && d="others on the tailnet ssh in; runs Homebrew's tailscale, not the app"
  [ "$TSC_GUI" = 1 ] && d="not possible with the Tailscale app, which is installed here"
  m_add tailscale-ssh "Tailscale SSH (--ssh)" "$d" sub "${TAILSCALE_SSH:-0}"
  if [ "$OS" = Darwin ]; then
    if [ -n "$KARA_BLOCK" ]; then m_add karabiner "Karabiner-Elements" "$KARA_BLOCK" off 0
    else m_add karabiner "Karabiner-Elements" "Caps Lock switches English / Chinese, held it is Hyper (asks for your password)" main "${INSTALL_KARABINER:-0}"; fi
  fi
  if [ -n "$SPOT_BLOCK" ]; then m_add spicetify "Spicetify" "$SPOT_BLOCK" off 0
  elif [ -n "$SPOT_DIR" ]; then
    m_add spicetify "Spicetify" "Spotify in Catppuccin Mocha, with the add-ons below" main "${INSTALL_SPICETIFY:-0}"
    for e in "${SPICE_ITEMS[@]}"; do
      IFS='|' read -r nm _ lab d <<< "$e"; on=1; spice_off "$nm" && on=0
      m_add "spice:$nm" "$lab" "$d" sub "$on"
    done
  fi
  [ -z "${NEW_PLUGINS:-}" ] || m_open claude # something new in a group: shown
  [ -z "${NEW_MY_SKILLS:-}" ] || m_open myskills
  [ -z "${CF_BEFORE:-}" ] || m_open cloudflare
  m_run
  INSTALL_NVIM="$(m_value nvim)"; INSTALL_TMUX="$(m_value tmux)"
  INSTALL_CLAUDE="$(m_value claude)"; CLAUDE_GIT_HOOK="$(m_value claude-githook)"; CLAUDE_AUTO_MODE="$(m_value claude-automode)"
  CLAUDE_PLUGINS=""
  for e in "${CLAUDE_WORKFLOW_PLUGINS[@]}"; do nm="${e%%|*}"; [ "$(m_value "plugin:$nm")" = 1 ] && CLAUDE_PLUGINS="$CLAUDE_PLUGINS $nm"; done
  CLAUDE_PLUGINS="${CLAUDE_PLUGINS# }"
  if [ -n "$DOCKER_TODO" ] && [ "$DOCKER_BLOCKED" = 0 ]; then INSTALL_DOCKER="$(m_value docker)"; fi
  [ -n "$TERM_OFFER" ] && SETUP_TERMINAL="$(m_value terminal)"
  [ "$FONT_OFFER" = 1 ] && INSTALL_FONT="$(m_value font)"
  SETUP_SSH="$(m_value ssh)"
  INSTALL_GH="$(m_value gh)"
  INSTALL_CLOUDFLARE="$(m_value cloudflare)"; CLOUDFLARE_OFF=""
  for e in "${CF_ITEMS[@]}"; do nm="${e%%|*}"; [ "$(m_value "cf:$nm")" = 1 ] || CLOUDFLARE_OFF="${CLOUDFLARE_OFF:+$CLOUDFLARE_OFF }$nm"; done
  INSTALL_PI="$(m_value pi)"; INSTALL_CODEX="$(m_value codex)"; INSTALL_MY_SKILLS="$(m_value myskills)"
  if names="$(my_skills_names 2>/dev/null)"; then
    MY_SKILLS_OFF=""; for p in $names; do [ "$(m_value "mysk:$p")" = 1 ] || MY_SKILLS_OFF="${MY_SKILLS_OFF:+$MY_SKILLS_OFF }$p"; done
    MY_SKILLS_KNOWN="$(echo $names)"
  fi
  INSTALL_TAILSCALE="$(m_value tailscale)"; TAILSCALE_SSH="$(m_value tailscale-ssh)"
  # an item that does not apply this time (another terminal, over ssh) keeps its earlier answer
  sv_s="${INSTALL_SPICETIFY:-}"; if [ -n "$SPOT_DIR" ] && [ -z "$SPOT_BLOCK" ]; then
    INSTALL_SPICETIFY="$(m_value spicetify)"; sv_s="$INSTALL_SPICETIFY"; SPICETIFY_OFF=""
    for e in "${SPICE_ITEMS[@]}"; do nm="${e%%|*}"; [ "$(m_value "spice:$nm")" = 1 ] || SPICETIFY_OFF="${SPICETIFY_OFF:+$SPICETIFY_OFF }$nm"; done
  fi
  sv_k="${INSTALL_KARABINER:-}"; [ -z "$KARA_BLOCK" ] && { INSTALL_KARABINER="$(m_value karabiner)"; sv_k="$INSTALL_KARABINER"; }
  SAVED_ANSWERS=0; ASKED=1
  sv_d="${INSTALL_DOCKER:-}"; [ -n "$DOCKER_TODO" ] && [ "$DOCKER_BLOCKED" = 0 ] && sv_d="${INSTALL_DOCKER:-0}"
  sv_t="${SETUP_TERMINAL:-}"; [ -n "$TERM_OFFER" ] && sv_t="${SETUP_TERMINAL:-1}"
  sv_f="${INSTALL_FONT:-}"; [ "$FONT_OFFER" = 1 ] && sv_f="${INSTALL_FONT:-1}"
  mkdir -p "$STATE_DIR"
  printf 'INSTALL_CLAUDE=%s\nCLAUDE_PLUGINS="%s"\nCLAUDE_PLUGINS_KNOWN="%s"\nINSTALL_DOCKER=%s\nSETUP_TERMINAL=%s\nINSTALL_FONT=%s\nSETUP_SSH=%s\nINSTALL_GH=%s\nINSTALL_CLOUDFLARE=%s\nCLOUDFLARE_OFF="%s"\nINSTALL_TAILSCALE=%s\nTAILSCALE_SSH=%s\nINSTALL_PI=%s\nINSTALL_CODEX=%s\nINSTALL_MY_SKILLS=%s\nMY_SKILLS_OFF="%s"\nMY_SKILLS_KNOWN="%s"\nINSTALL_SPICETIFY=%s\nINSTALL_NVIM=%s\nINSTALL_TMUX=%s\nCLAUDE_GIT_HOOK=%s\nCLAUDE_AUTO_MODE=%s\nSPICETIFY_OFF="%s"\nINSTALL_KARABINER=%s\n' \
    "$INSTALL_CLAUDE" "$CLAUDE_PLUGINS" "$ALL_PLUGINS" "$sv_d" "$sv_t" "$sv_f" \
    "${SETUP_SSH:-1}" "${INSTALL_GH:-1}" "$INSTALL_CLOUDFLARE" "$CLOUDFLARE_OFF" "$INSTALL_TAILSCALE" "$TAILSCALE_SSH" "$INSTALL_PI" "$INSTALL_CODEX" "$INSTALL_MY_SKILLS" "${MY_SKILLS_OFF:-}" "${MY_SKILLS_KNOWN:-}" "$sv_s" "$INSTALL_NVIM" "$INSTALL_TMUX" "$CLAUDE_GIT_HOOK" "$CLAUDE_AUTO_MODE" "${SPICETIFY_OFF:-}" "$sv_k" > "$ANSWERS"
fi
KARA_OFF=0; [ "${INSTALL_KARABINER:-}" = 0 ] && KARA_OFF=1 # turned off by choice (not just never asked): the rule goes
: "${INSTALL_CLAUDE:=0}" "${INSTALL_DOCKER:=0}" "${SETUP_TERMINAL:=1}" "${INSTALL_FONT:=1}" "${SETUP_SSH:=1}" \
  "${INSTALL_GH:=1}" "${INSTALL_CLOUDFLARE:=${CF_BEFORE:-0}}" "${INSTALL_PI:=0}" "${INSTALL_CODEX:=0}" "${INSTALL_TAILSCALE:=0}" "${TAILSCALE_SSH:=0}" "${INSTALL_MY_SKILLS:=1}" "${INSTALL_SPICETIFY:=0}" \
  "${INSTALL_NVIM:=1}" "${INSTALL_TMUX:=1}" "${CLAUDE_GIT_HOOK:=1}" "${CLAUDE_AUTO_MODE:=0}" "${INSTALL_KARABINER:=0}"
INSTALL_CLOUDFLARED=0; NPM_ON=() # of the Cloudflare tools: from its releases or Homebrew, and the ones from npm
if [ "$INSTALL_CLOUDFLARE" = 1 ]; then
  cf_off cloudflared || INSTALL_CLOUDFLARED=1
  for e in "${CF_ITEMS[@]:1}"; do cf_off "${e%%|*}" || NPM_ON+=("$e"); done
fi
WANT_NODE=0 # for the LSP servers, pi, Codex, Wrangler, cf, and the edits of Claude's settings (node -e)
{ [ "$INSTALL_NVIM" = 1 ] || [ "$INSTALL_PI" = 1 ] || [ "$INSTALL_CODEX" = 1 ] || [ "$INSTALL_CLAUDE" = 1 ] || [ ${#NPM_ON[@]} -gt 0 ]; } && WANT_NODE=1
DF_WHERE="~/.config/dotfiles" # where the config files go, for the plan and the summary
[ "$INSTALL_TMUX" = 1 ] && DF_WHERE="~/.tmux.conf.local, $DF_WHERE"
[ "$INSTALL_NVIM" = 1 ] && DF_WHERE="~/.config/nvim, $DF_WHERE"
if [ "$INSTALL_SPICETIFY" = 1 ] && { [ -z "$SPOT_DIR" ] || [ -n "$SPOT_BLOCK" ]; }; then
  warn "Spicetify skipped: ${SPOT_BLOCK:-the Spotify desktop app is not installed here}"; INSTALL_SPICETIFY=0
fi
[ "$INSTALL_SPICETIFY" = 1 ] || SPOT_FIX=0
if [ "$INSTALL_KARABINER" = 1 ] && [ -n "$KARA_BLOCK" ]; then
  warn "Karabiner-Elements skipped: $KARA_BLOCK"; INSTALL_KARABINER=0
fi
if [ "$INSTALL_CLAUDE" = 1 ]; then CLAUDE_PLUGINS="${CLAUDE_PLUGINS-$ALL_PLUGINS}"; else CLAUDE_PLUGINS=""; fi
MY_SKILLS_CHOSEN="$INSTALL_MY_SKILLS" # turned off here (not by Claude Code being off): cck is removed
[ "$INSTALL_CLAUDE" = 1 ] || INSTALL_MY_SKILLS=0
ask_line() { # ask_line PROMPT DEFAULT: one line from the terminal, DEFAULT when empty
  local a=""
  printf '  %s %s%s%s ' "$1" "$D" "${2:+[$2]}" "$N" >/dev/tty
  IFS= read -r a </dev/tty || true
  printf '%s' "${a:-$2}"
}
ask_yn() { # ask_yn QUESTION NO-WORD: one key on the terminal, true for y / Enter, false for n / q / Esc
  local k=""; printf '\n  %s %s[Y/n]%s ' "$1" "$TD" "$TN" >/dev/tty
  tty_keys
  while :; do
    IFS= read -rsn1 k </dev/tty || k=n
    case "$k" in [Yy]|""|[Nn]|[Qq]|"$ESC") break ;; esac # any other key does nothing
  done
  tty_back
  case "$k" in [Nn]|[Qq]|"$ESC") printf '%s\n' "$2" >/dev/tty; return 1 ;; esac
  printf 'yes\n\n' >/dev/tty
}
# Picked in the checklist and not connected yet: it connects at the end (on a terminal; with
# TAILSCALE_AUTHKEY also without one). Known now, as it may need sudo's password before the install.
TSC_CONNECT=0; TSC_SIGNIN=0 # TSC_SIGNIN: not signed in either, so the control server can still change
if [ "$INSTALL_TAILSCALE" = 1 ] && [ -z "${TAILSCALE_AUTHKEY:-}" ] && [ "$HAS_TTY" = 1 ] && [ "${ASSUME_YES:-0}" != 1 ]; then
  v=""; if [ -n "$TSC_CLI" ] && { [ "$TSC_MODE" = system ] || "$TSC_CLI" daemon status >/dev/null 2>&1; }; then v="$(tsc_state)"; fi
  case "$v" in Running) ;; Stopped) TSC_CONNECT=1 ;; *) TSC_CONNECT=1; TSC_SIGNIN=1 ;; esac
fi
TSC_CONF="$STATE_DIR/tailscale"; TSC_SERVER=""
if [ "$INSTALL_TAILSCALE" = 1 ]; then
  tsc_new=0; tsc_prev="$(sed -n 's/^TS_LOGIN_SERVER=//p' "$TSC_CONF" 2>/dev/null | tail -n 1 || true)"
  if [ -n "${TAILSCALE_LOGIN_SERVER+set}" ]; then TSC_SERVER="$TAILSCALE_LOGIN_SERVER"; tsc_new=1
  elif [ -f "$TSC_CONF" ] && [ "${DOTFILES_ASK:-0}" != 1 ] && [ "$TSC_SIGNIN" = 0 ]; then TSC_SERVER="$tsc_prev"
  elif [ "$HAS_TTY" = 1 ]; then
    printf '\n  %sTailscale%s %s(saved only on this machine, in %s)%s\n' "$B" "$N" "$D" "${TSC_CONF/#$HOME/$TILDE}" "$N" >/dev/tty
    printf '  %sEnter for Tailscale itself, or the URL of your Headscale server%s\n' "$D" "$N" >/dev/tty
    TSC_SERVER="$(ask_line "Control server:" "${tsc_prev:-tailscale}")"; tsc_new=1
  fi
  case "$TSC_SERVER" in
    ""|tailscale|Tailscale|default) TSC_SERVER="" ;;
    http://*|https://*) ;;
    *) TSC_SERVER="https://$TSC_SERVER" ;;
  esac
  TSC_SERVER="${TSC_SERVER%/}"
fi
TSC_NAME=""
if [ "$INSTALL_TAILSCALE" = 1 ]; then
  TSC_NAME="$(sed -n 's/^TS_HOSTNAME=//p' "$TSC_CONF" 2>/dev/null | tail -n 1 || true)"
  if [ -n "${TAILSCALE_HOSTNAME+set}" ]; then TSC_NAME="$TAILSCALE_HOSTNAME"; tsc_new=1
  elif [ "$TSC_CONNECT" = 1 ]; then
    v="$(hostname -s 2>/dev/null || hostname)"
    printf '\n  %sEnter to keep this machine'"'"'s own name%s\n' "$D" "$N" >/dev/tty
    TSC_NAME="$(ask_line "Tailscale name for this machine:" "${TSC_NAME:-$v}")"; tsc_new=1
    [ "$TSC_NAME" = "$v" ] && TSC_NAME=""
  fi
  [ "$tsc_new" = 0 ] || ( mkdir -p "$STATE_DIR"; umask 077
    printf 'TS_LOGIN_SERVER=%s\n' "$TSC_SERVER" > "$TSC_CONF"; [ -z "$TSC_NAME" ] || printf 'TS_HOSTNAME=%s\n' "$TSC_NAME" >> "$TSC_CONF" )
fi
CLAUDE_PLUGINS="$(echo ${CLAUDE_PLUGINS:-})" # normalize spaces
case "$CLAUDE_PLUGINS" in none|NONE) CLAUDE_PLUGINS="" ;; esac
if [ "$INSTALL_DOCKER" = 1 ] && [ "$DOCKER_BLOCKED" = 1 ]; then warn "Docker needs sudo, which you do not have here: ask an admin (or use rootless Docker / Podman)"; fi
[ "$INSTALL_DOCKER" = 1 ] && [ "$DOCKER_BLOCKED" = 0 ] || DOCKER_TODO=""
[ "$SETUP_TERMINAL" = 1 ] || { USE_ITERM=0; USE_GHOSTTY=0; }
want_font=0; [ "$FONT_OFFER" = 1 ] && [ "$INSTALL_FONT" = 1 ] && want_font=1
n=0; for p in $CLAUDE_PLUGINS; do n=$((n + 1)); done
CH=""
if [ "$INSTALL_NVIM" = 1 ]; then CH="Neovim"; else CH="no Neovim"; fi
if [ "$INSTALL_TMUX" = 1 ]; then CH="$CH $S_DOT tmux"; else CH="$CH $S_DOT no tmux"; fi
if [ "$INSTALL_CLAUDE" = 1 ]; then CH="$CH $S_DOT Claude Code ($n plugins)"; else CH="$CH $S_DOT no Claude Code"; fi
if [ -n "$DOCKER_TODO" ]; then CH="$CH $S_DOT Docker"; fi
if [ "$USE_ITERM" = 1 ] || [ "$USE_GHOSTTY" = 1 ]; then CH="$CH $S_DOT terminal setup"; fi
[ "$want_font" = 1 ] && CH="$CH $S_DOT Nerd Font"
[ "$SETUP_SSH" = 1 ] && CH="$CH $S_DOT SSH tools"
[ "$INSTALL_MY_SKILLS" = 1 ] && CH="$CH $S_DOT my skills"
[ "$INSTALL_GH" = 1 ] && CH="$CH $S_DOT gh"
[ "$INSTALL_CLOUDFLARE" = 1 ] && CH="$CH $S_DOT Cloudflare"
[ "$INSTALL_PI" = 1 ] && CH="$CH $S_DOT pi"
[ "$INSTALL_CODEX" = 1 ] && CH="$CH $S_DOT Codex"
[ "$INSTALL_SPICETIFY" = 1 ] && CH="$CH $S_DOT Spicetify"
[ "$INSTALL_KARABINER" = 1 ] && CH="$CH $S_DOT Karabiner"
if [ "$INSTALL_TAILSCALE" = 1 ]; then
  tsc_where="${TSC_SERVER#*://}"
  [ "$TSC_MODE" = user ] && tsc_where="userspace${tsc_where:+, $tsc_where}"
  [ -n "$TSC_NAME" ] && tsc_where="$TSC_NAME${tsc_where:+, $tsc_where}"
  CH="$CH $S_DOT Tailscale${tsc_where:+ ($tsc_where)}"; [ "$TAILSCALE_SSH" = 1 ] && CH="$CH + SSH"
fi
if [ "$SAVED_ANSWERS" = 1 ]; then CH="$CH  ${D}(saved; DOTFILES_ASK=1 to change)${N}"
elif [ "${ASKED:-0}" = 1 ]; then CH="$CH  ${D}(saved for next time; DOTFILES_ASK=1 asks again)${N}"; fi
log "Choices: $CH"
[ -n "${NEW_PLUGINS:-}" ] && log "New in the Claude plugin list: $NEW_PLUGINS"
[ -n "${NEW_MY_SKILLS:-}" ] && log "New in My Claude skills: $NEW_MY_SKILLS"
export GIT_TERMINAL_PROMPT=0
[ "$UI" = 1 ] || log "Checking what is installed and the latest versions"
# NV_REQ / NV_OPT only with Neovim (compilers for the treesitter parsers, clangd, images in nvim)
NV_REQ=(); NV_OPT=()
case "$PM" in
  brew)    OS_REQ=(git ripgrep:rg fd)
           OS_OPT=(fzf iproute2mac:ip)
           NV_REQ=(neovim:nvim); NV_OPT=(tree-sitter-cli:tree-sitter lazygit imagemagick:magick ghostscript:gs)
           [ "$WANT_NODE" = 1 ] && OS_REQ+=(node)
           [ "$SETUP_SSH" = 1 ] && OS_OPT+=(trzsz-go:trzsz trzsz-ssh:tssh tsshd) ;;
  apt-get) OS_REQ=(git curl unzip tar gzip xz-utils:xz findutils:find ripgrep:rg)
           OS_OPT=(fd-find:fdfind xclip perl wget)
           NV_REQ=(build-essential); NV_OPT=(clangd imagemagick ghostscript:gs) ;;
  dnf|yum) OS_REQ=(git curl unzip tar gzip xz findutils:find)
           OS_OPT=(ripgrep:rg fd-find:fd xclip perl wget)
           NV_REQ=(gcc gcc-c++:g++ make); NV_OPT=(clang-tools-extra:clangd ImageMagick:magick ghostscript:gs) ;;
  pacman)  OS_REQ=(git curl unzip tar gzip xz findutils:find ripgrep:rg)
           OS_OPT=(fd xclip perl wget)
           NV_REQ=(base-devel); NV_OPT=(clang:clangd imagemagick:magick ghostscript:gs)
           # Node.js needs it; optional, as it is part of gcc-libs where there is no package of this name
           [ "$WANT_NODE" = 1 ] && OS_OPT+=(libatomic) ;;
  zypper)  OS_REQ=(git curl unzip tar gzip xz findutils:find ripgrep:rg)
           OS_OPT=(fd xclip perl wget)
           NV_REQ=(gcc gcc-c++:g++ make); NV_OPT=(clang-tools:clangd ImageMagick:magick ghostscript:gs) ;;
esac
[ "$INSTALL_TMUX" = 1 ] && OS_REQ+=(tmux)
[ "$INSTALL_NVIM" = 1 ] && { OS_REQ+=("${NV_REQ[@]}"); OS_OPT+=("${NV_OPT[@]}"); }
[ "$PM" = brew ] && [ "$INSTALL_GH" = 1 ] && OS_OPT+=(gh)
[ "$PM" = brew ] && [ "$INSTALL_CLOUDFLARED" = 1 ] && OS_OPT+=(cloudflared)
BREW_LIST=""
if [ "$PM" = brew ] && has brew; then BREW_LIST=" $(brew list --formula -1 2>/dev/null | tr '\n' ' ' || true) "; fi
pkg_installed() { # pkg_installed PACKAGE
  local s
  case "$PM" in
    brew)    case "$BREW_LIST" in *" $1 "*) return 0 ;; esac; return 1 ;;
    apt-get) s="$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" || return 1
             case "$s" in *" installed") return 0 ;; esac; return 1 ;;
    dnf|yum|zypper) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
    pacman)  pacman -Q "$1" >/dev/null 2>&1 || pacman -Qg "$1" >/dev/null 2>&1 ;;
  esac
}
spec_installed() { # spec_installed PACKAGE[:COMMAND]
  local pkg="${1%%:*}" cmd=""
  case "$1" in *:*) cmd="${1#*:}" ;; *) has "$1" && return 0 ;; esac
  { [ -n "$cmd" ] && has "$cmd"; } || pkg_installed "$pkg"
}
pkg_version() { # pkg_version PACKAGE: version the package manager would install, empty if unknown
  local v=""
  case "$PM" in
    brew)    # from one `brew info` call for all missing formulae (BREW_INFO, below)
             v="$(printf '%s\n' "$BREW_INFO" | awk -v p="==> $1: stable" 'index($0, p) == 1 {sub(/,.*/, "", $4); print $4}')" ;;
    apt-get) v="$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2}' || true)" ;;
    dnf|yum) v="$(printf '%s\n' "$PKG_INFO" | awk -v p="$1" '$1 == p {x = $2} END {print x}')" ;; # (PKG_INFO, below)
    pacman)  v="$(pacman -Si "$1" 2>/dev/null | awk -F': *' '/^Version/ {print $2}' || true)" ;;
    zypper)  v="$(zypper -q --non-interactive info "$1" </dev/null 2>/dev/null | awk -F': *' '/^Version/ {print $2}' || true)" ;;
  esac
  [ "$v" = "(none)" ] && v=""
  printf '%s' "${v%%$'\n'*}"
}
pkg_installed_version() { # pkg_installed_version PACKAGE
  local v=""
  case "$PM" in
    brew)    v="$(brew list --versions "$1" 2>/dev/null | head -n 1 | tr ' ' '\n' | sed 1d | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)" ;;
    apt-get) v="$(dpkg-query -W -f='${Version}' "$1" 2>/dev/null || true)" ;;
    dnf|yum|zypper) v="$(rpm -q --qf '%{VERSION}-%{RELEASE}\n' --whatprovides "$1" 2>/dev/null || true)" ;;
    pacman)  v="$(pacman -Q "$1" 2>/dev/null || true)"; v="${v##* }" ;;
  esac
  printf '%s' "${v%%$'\n'*}"
}
MISS_REQ=(); MISS_OPT=()
for s in "${OS_REQ[@]}"; do spec_installed "$s" || MISS_REQ+=("${s%%:*}"); done
for s in "${OS_OPT[@]}"; do spec_installed "$s" || MISS_OPT+=("${s%%:*}"); done
# dnf / yum: one query for all missing packages, as each query loads the repositories' metadata (minutes
# as a user); none without sudo, as nothing can be installed then
PKG_INFO=""
if { [ "$PM" = dnf ] || [ "$PM" = yum ]; } && [ "$SUDO_OK" != 0 ] && [ $((${#MISS_REQ[@]} + ${#MISS_OPT[@]})) -gt 0 ]; then
  step "Checking the OS packages ($PM)"
  if [ "$PM" = dnf ]; then
    PKG_INFO="$(with_timeout 180 dnf -q --assumeno repoquery --latest-limit 1 --qf '%{name} %{version}-%{release}\n' \
      ${MISS_REQ[@]+"${MISS_REQ[@]}"} ${MISS_OPT[@]+"${MISS_OPT[@]}"} </dev/null 2>/dev/null || true)"
  else
    PKG_INFO="$(with_timeout 180 yum -q --assumeno list available ${MISS_REQ[@]+"${MISS_REQ[@]}"} ${MISS_OPT[@]+"${MISS_OPT[@]}"} \
      </dev/null 2>/dev/null | awk 'NF >= 2 && $2 ~ /^[0-9]/ { sub(/\.[^.]*$/, "", $1); print $1, $2 }' || true)"
  fi
  step_end
fi
if { [ "$PM" = dnf ] || [ "$PM" = yum ]; } && [ "$SUDO_OK" != 0 ] && [ ${#MISS_OPT[@]} -gt 0 ]; then
  keep=()
  for p in "${MISS_OPT[@]}"; do
    if [ -n "$(pkg_version "$p")" ]; then keep+=("$p"); else log "optional package $p: in no enabled repository (EPEL?), skipped"; fi
  done
  MISS_OPT=(${keep[@]+"${keep[@]}"})
fi
NEED_BREW=0; [ "$PM" = brew ] && ! has brew && NEED_BREW=1
[ "$NEED_BREW" = 1 ] && [ "${NO_SUDO:-0}" = 1 ] \
  && die "Homebrew is not installed and needs sudo to install, but NO_SUDO=1 is set (install Homebrew first, or run without NO_SUDO=1)"
NEED_OS=0; [ ${#MISS_REQ[@]} -gt 0 ] || [ ${#MISS_OPT[@]} -gt 0 ] || [ "$NEED_BREW" = 1 ] && NEED_OS=1
BREW_UPD_PID=""
if [ "$PM" = brew ] && [ "$NEED_BREW" = 0 ]; then # also to find newer versions of the tools below
  ( brew update --quiet >/dev/null 2>&1 ) &
  BREW_UPD_PID=$!
fi
INDEX_FRESH=0
if [ "$NEED_OS" = 1 ] && [ "$(id -u)" -eq 0 ]; then
  case "$PM" in
    apt-get) with_timeout 180 apt-get update -qq </dev/null >/dev/null 2>&1 && INDEX_FRESH=1 ;;
    zypper)  with_timeout 180 zypper --non-interactive -q refresh </dev/null >/dev/null 2>&1 && INDEX_FRESH=1 ;;
  esac # (failed: refreshed again with the others, in the plan)
fi
NEED_SYS="$NEED_OS"
nvim_ok() { # Neovim on PATH and >= 0.11
  local v; v="$(nvim --version 2>/dev/null)" || return 1
  v="$(printf '%s' "${v%%$'\n'*}" | sed -E 's/^NVIM v([0-9]+)\.([0-9]+).*/\1 \2/')"
  set -- $v
  [ "${1:-0}" -gt 0 ] 2>/dev/null || [ "${2:-0}" -ge 11 ] 2>/dev/null
}
node_ok() { has node && [ "$(node -v | cut -d. -f1 | tr -d v)" -ge 18 ]; }
ts_works() { local v; v="$("$1" --version 2>&1)" || return 1; case "$v" in *GLIBC*) return 1 ;; esac; return 0; }
first_line() { printf '%s' "${1%%$'\n'*}"; }
gh_latest() { # gh_latest OWNER/REPO: tag of the latest GitHub release, empty on failure
  local u="" url="https://github.com/$1/releases/latest" i
  for i in 1 2; do
    if has curl; then
      u="$(curl -fsSI --connect-timeout 10 --max-time 20 -o /dev/null -w '%{redirect_url}' "$url" 2>/dev/null || true)"
      case "$u" in */tag/*) ;; *) u="$(curl -fsSL --connect-timeout 10 --max-time 30 -o /dev/null -w '%{url_effective}' "$url" 2>/dev/null || true)" ;; esac
    else u="$(wget -S --spider -T 20 --max-redirect=0 "$url" 2>&1 || true)"
         u="$(printf '%s\n' "$u" | awk '/^ *Location:/ {x = $2} END {print x}')"; fi
    case "$u" in */tag/*) printf '%s' "${u##*/tag/}"; return 0 ;; esac
    [ "$i" = 1 ] && sleep 2
  done
  return 0
}
ver_lt() { # ver_lt A B: version A is older than B (a leading v is ignored)
  local a="${1#v}" b="${2#v}"
  [ "$a" != "$b" ] && [ "$(printf '%s\n%s\n' "$a" "$b" | sort -t. -k1,1n -k2,2n -k3,3n | head -n 1)" = "$a" ]
}
outdated() { # outdated CURRENT LATEST: true when not installed, or a newer version is known (never a downgrade)
  [ -z "$1" ] || { [ -n "$2" ] && ver_lt "$1" "$2"; }
}
differs() { [ -z "$1" ] || { [ -n "$2" ] && [ "$1" != "$2" ]; }; } # for commits, which have no order
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
OH_MY_TMUX="$DATA_HOME/oh-my-tmux"
git_update() { # git_update DIR: "OLD NEW COUNT" when the upstream is ahead, empty otherwise
  local d="$1" n
  timeout_cmd 60 git -c safe.directory="$d" -C "$d" fetch -q 2>/dev/null || return 0
  n="$(git -c safe.directory="$d" -C "$d" rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)"
  [ "$n" -gt 0 ] 2>/dev/null || return 0
  printf '%s %s %s' "$(git -c safe.directory="$d" -C "$d" rev-parse --short HEAD)" \
    "$(git -c safe.directory="$d" -C "$d" rev-parse --short '@{u}')" "$n"
}
timeout_cmd() { with_timeout "$@" </dev/null; }
CPUS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)"
MEM_FREE_MB=""
[ -r /proc/meminfo ] && MEM_FREE_MB="$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)"
SERIAL="${DOTFILES_SERIAL:-}"
if [ -z "$SERIAL" ]; then SERIAL=0; [ -n "$MEM_FREE_MB" ] && [ "$MEM_FREE_MB" -lt 2048 ] && SERIAL=1; fi
BUILD_JOBS="$CPUS"
if [ -n "$MEM_FREE_MB" ] && [ $((MEM_FREE_MB / 512)) -lt "$BUILD_JOBS" ]; then BUILD_JOBS=$((MEM_FREE_MB / 512)); fi
[ "$BUILD_JOBS" -ge 1 ] 2>/dev/null || BUILD_JOBS=1
[ "$SERIAL" = 1 ] && [ "$BUILD_JOBS" -gt 2 ] && BUILD_JOBS=2
MASON_JOBS=16; [ "$SERIAL" = 1 ] && MASON_JOBS=2
export DOTFILES_BUILD_JOBS="$BUILD_JOBS" DOTFILES_MASON_JOBS="$MASON_JOBS"
[ "$SERIAL" = 1 ] && [ -z "${DOTFILES_SERIAL:-}" ] && log "${MEM_FREE_MB} MB of memory free: installing one step at a time, so the machine stays responsive"
TMP="$(mktemp -d)"
gitg() { env -u GIT_CONFIG_GLOBAL git "$@"; }
if has git && git config --global --includes --get-regexp '^url\..*\.insteadof$' >/dev/null 2>&1; then
  : > "$TMP/gitconfig"
  git config --global --includes --list 2>/dev/null | { grep -iv -e '^url\.' -e '^include\.' -e '^includeif\.' || true; } | while IFS= read -r kv; do
    case "$kv" in # a key without "=" is a boolean written without a value ([http] sslVerify)
      *=*) git config -f "$TMP/gitconfig" --add "${kv%%=*}" "${kv#*=}" 2>/dev/null || true ;;
      *)   git config -f "$TMP/gitconfig" --add "$kv" true 2>/dev/null || true ;;
    esac
  done
  export GIT_CONFIG_GLOBAL="$TMP/gitconfig"
fi
free_mb() { df -Pk "$1" 2>/dev/null | awk 'NR == 2 { print int($4 / 1024) }'; }
stopped() {
  local rc="$1" h t
  [ "$rc" = 0 ] || [ "$rc" = 130 ] || [ "${DIED:-0}" = 1 ] || {
    h="$(free_mb "$HOME")"; t="$(free_mb "${TMPDIR:-/tmp}")"
    printf '\n  %s%s%s Stopped unexpectedly (exit %s). Free space: %s MB in ~, %s MB in %s.\n' \
      "$R" "$S_BAD" "$N" "$rc" "${h:-?}" "${t:-?}" "${TMPDIR:-/tmp}" >&4
    printf '    %sA full disk or quota stops downloads (tar "Wrote only", curl (23)). Free some space\n    (df -h ~ /tmp; du -sh ~/.cache ~/.local/share/* | sort -h), then run it again. Log: %s%s\n' \
      "$D" "$INSTALL_LOG" "$N" >&4
  } 2>/dev/null || true
}
trap 'rc=$?; trap "" INT USR1; [ -z "$UI_INT" ] || kill "$UI_INT" 2>/dev/null || true; jobs_stop || true; spin_stop || true; [ "$UI" = 1 ] && printf "%s[?25h" "$ESC" >&3 || true; tty_back; stopped "$rc"; rm -rf "$TMP"' EXIT
SPACE_HOME="$(free_mb "$HOME")"; SPACE_TMP="$(free_mb "$TMP")"
if [ -n "$SPACE_HOME" ] && [ "$SPACE_HOME" -lt 500 ]; then
  die "only $SPACE_HOME MB free in ~ ($HOME); free at least 2 GB (df -h ~; du -sh ~/.cache ~/.local/share/* | sort -h), then run this again"
fi
if [ -n "$SPACE_TMP" ] && [ "$SPACE_TMP" -lt 300 ]; then
  die "only $SPACE_TMP MB free for temporary files (${TMPDIR:-/tmp}); free some space there, or run with TMPDIR=~/tmp"
fi
[ -n "$SPACE_HOME" ] && [ "$SPACE_HOME" -lt 2048 ] && warn "only $SPACE_HOME MB free in ~: a first install needs about 2 GB"
LOOKUP="$TMP/lookup"; mkdir -p "$LOOKUP"
L_PIDS=(); L_LABELS=()
lookup() { # lookup NAME LABEL FUNCTION...
  local name="$1" label="$2"; shift 2
  ( "$@" > "$LOOKUP/$name" 2>/dev/null || true ) &
  L_PIDS+=("$!"); L_LABELS+=("$label")
}
lookup_result() { cat "$LOOKUP/$1" 2>/dev/null || true; }
lk_node() {
  fetch_quiet https://nodejs.org/dist/index.tab | awk -F'\t' 'NR > 1 && $10 != "-" && $10 != "" && !x {x = $1} END {print x}'
}
lk_python() {
  { timeout_cmd 60 "$(command -v uv)" python list --only-downloads 2>/dev/null \
      || timeout_cmd 60 "$(command -v uv)" python list 2>/dev/null; } \
    | sed -n 's/^cpython-\([0-9]*\.[0-9]*\.[0-9]*\)-.*/\1/p' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1
}
lk_appcast() { # lk_appcast URL: "VERSION ZIP-URL" of the newest release in a macOS app's update feed (Sparkle)
  fetch_quiet "$1" | perl -0ne '
    while (/<item>(.*?)<\/item>/sg) {
      my $i = $1; my $v;
      if ($i =~ /<sparkle:shortVersionString>(\d+(?:\.\d+)+)</) { $v = $1 }
      elsif ($i =~ /sparkle:version="(\d+(?:\.\d+)+)"/) { $v = $1 }
      print "$v $1\n" if defined $v && $i =~ /<enclosure[^>]*\burl="([^"]+)"/;
    }' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1
}
lk_claude() {
  fetch_quiet https://registry.npmjs.org/@anthropic-ai/claude-code/latest | grep -o '"version":"[^"]*"' | sed -n '1s/.*:"\(.*\)"/\1/p'
}
NVIM_REPO=neovim/neovim
GLIBC_VER="$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{ print $2 }' || true)"; gm="${GLIBC_VER#2.}"; gm="${gm%%.*}"
case "$GLIBC_VER" in 2.[0-9]*) [ "$gm" -lt 34 ] 2>/dev/null && NVIM_REPO=neovim/neovim-releases ;; esac
[ "$USE_PM" = 0 ] && [ "$INSTALL_NVIM" = 1 ] && lookup nvim "Neovim" gh_latest "$NVIM_REPO"
[ "$USE_GHOSTTY" = 1 ] && [ -d /Applications/Ghostty.app ] && lookup ghostty_app "Ghostty" lk_appcast https://release.files.ghostty.org/appcast.xml
[ "$USE_ITERM" = 1 ] && [ -d /Applications/iTerm.app ] && lookup iterm_app "iTerm2" lk_appcast https://iterm2.com/appcasts/final_modern.xml
[ "$USE_PM" = 0 ] && [ "$WANT_NODE" = 1 ] && lookup node "Node.js LTS" lk_node
[ "$USE_PM" = 0 ] && [ "$INSTALL_NVIM" = 1 ] && lookup ts "tree-sitter CLI" gh_latest tree-sitter/tree-sitter
lookup uv "uv" gh_latest astral-sh/uv
if [ -z "${PYTHON_VERSION:-}" ] && has uv; then lookup python "Python" lk_python; fi
lk_tailscale() { # the version of Tailscale's static build for this machine
  fetch_quiet "https://pkgs.tailscale.com/stable/?mode=json" | grep -o "tailscale_[0-9.]*_${ARCH}\.tgz" | head -n 1 | sed 's/^tailscale_//; s/_.*//'
}
[ "$INSTALL_TAILSCALE" = 1 ] && [ "$TSC_MODE" = user ] && lookup tailscale "Tailscale" lk_tailscale
[ "$want_font" = 1 ] && [ "$PM" != brew ] && lookup font "Nerd Font" gh_latest ryanoasis/nerd-fonts
lk_dotfiles() { # the commit this install would use
  if [ -n "$DOTFILES_DIR" ]; then git -c safe.directory="$DOTFILES_DIR" -C "$DOTFILES_DIR" rev-parse HEAD 2>/dev/null
  elif has git; then timeout_cmd 30 git ls-remote "$DOTFILES_REPO" HEAD 2>/dev/null | awk '{print $1}'; fi
}
lookup dotfiles "dotfiles" lk_dotfiles
lk_npm() { # lk_npm PACKAGE: its latest version on npm (a / in the name is %2F)
  fetch_quiet "https://registry.npmjs.org/$1/latest" | grep -o '"version": *"[^"]*"' | head -n 1 | sed 's/.*"\([^"]*\)"$/\1/'
}
[ "$INSTALL_PI" = 1 ] && lookup pi "pi" lk_npm @earendil-works%2Fpi-coding-agent
[ "$INSTALL_CODEX" = 1 ] && lookup codex "Codex" lk_npm @openai%2Fcodex
for e in ${NPM_ON[@]+"${NPM_ON[@]}"}; do IFS='|' read -r nm lab _ <<< "$e"; lookup "npm_$nm" "$lab" lk_npm "$nm"; done
# Spicy Lyrics' own build is a one-line loader that imports the latest release from its CDN, so it updates
# itself; only the loader is kept here (a copy from Marketplace as well would load it twice)
SPICY_URL=https://raw.githubusercontent.com/Spikerko/spicy-lyrics/main/builds/spicy-lyrics.mjs
SPICE_OPT="$LOCAL_OPT/spicetify"; SPICE_CFG="$CONFIG_HOME/spicetify"; SPICE_THEME="$DATA_HOME/catppuccin-spicetify"
if [ "$INSTALL_SPICETIFY" = 1 ]; then
  lookup spicetify "Spicetify" gh_latest spicetify/cli
  spice_off marketplace || lookup marketplace "Spicetify Marketplace" gh_latest spicetify/marketplace
  [ -d "$SPICE_THEME/.git" ] && lookup spice_theme "Catppuccin for Spotify" git_update "$SPICE_THEME"
  spice_off spicy-lyrics.mjs || lookup spicy "Spicy Lyrics" fetch_quiet "$SPICY_URL"
fi
[ "$INSTALL_TMUX" = 1 ] && [ -d "$OH_MY_TMUX/.git" ] && lookup omt "Oh my tmux!" git_update "$OH_MY_TMUX"
if [ "$INSTALL_CLAUDE" = 1 ]; then
  lookup claude "Claude Code" lk_claude
  has claude && lookup claude_plugins "Claude plugins" timeout_cmd 60 claude plugin list
fi
# Single binaries from GitHub releases into ~/.local/bin (Linux; macOS takes them from Homebrew).
# name|label|repo|asset (a .tar.gz, or the binary itself)|folder in the archive|files (the last one is checked)|when|note
# In asset and folder: @V the version, @X x86_64 / aarch64, @Y x86_64 / arm64, @A amd64 / arm64
REL_TOOLS=(
  "lazygit|lazygit|jesseduffield/lazygit|lazygit_@V_Linux_@Y.tar.gz||lazygit|INSTALL_NVIM|"
  "gh|GitHub CLI (gh)|cli/cli|gh_@V_linux_@A.tar.gz|gh_@V_linux_@A/bin|gh|INSTALL_GH|"
  "cloudflared|cloudflared|cloudflare/cloudflared|cloudflared-linux-@A||cloudflared|INSTALL_CLOUDFLARED|Cloudflare Tunnel"
  "fzf|fzf|junegunn/fzf|fzf-@V-linux_@A.tar.gz||fzf||Ctrl-R, Ctrl-T, Alt-C in the shell"
  "trzsz|trzsz|trzsz/trzsz-go|trzsz_@V_linux_@X.tar.gz|trzsz_@V_linux_@X|trz tsz trzsz|SETUP_SSH|tsz / trz: download / upload over ssh"
  "tssh|tssh|trzsz/trzsz-ssh|tssh_@V_linux_@X.tar.gz|tssh_@V_linux_@X|tssh|SETUP_SSH|ssh with file transfer, host menu"
  "tsshd|tsshd|trzsz/tsshd|tsshd_@V_linux_@X.tar.gz|tsshd_@V_linux_@X|tsshd|SETUP_SSH|server side of tssh --udp: sessions survive sleep"
)
REL_ON=() # the indexes of the tools wanted here
if [ "$USE_PM" = 0 ]; then
  for i in "${!REL_TOOLS[@]}"; do
    IFS='|' read -r nm _ repo _ _ _ when _ <<< "${REL_TOOLS[$i]}"
    [ -z "$when" ] || [ "${!when}" = 1 ] || continue
    REL_ON+=("$i"); lookup "rel_$nm" "$nm" gh_latest "$repo"
  done
fi
lookup_wait() {
  local i n=${#L_PIDS[@]} start=$SECONDS shown="" pending
  [ "$n" -gt 0 ] || return 0
  [ "$UI" = 1 ] || echo "   looking up: ${L_LABELS[*]}"
  while :; do
    pending=""
    for i in "${!L_PIDS[@]}"; do
      case " $shown " in *" $i "*) continue ;; esac
      if kill -0 "${L_PIDS[$i]}" 2>/dev/null; then pending="$pending, ${L_LABELS[$i]}"; continue; fi
      shown="$shown $i"
      [ "$UI" = 1 ] || printf '   %-20s done (%ss)\n' "${L_LABELS[$i]}" "$((SECONDS - start))"
    done
    [ -z "$pending" ] && break
    if [ "$UI" = 1 ]; then
      w=$((COLS - 24)); [ "$w" -gt 0 ] || w=0; p="${pending#, }"; w="${p:0:$w}"
      printf '\r%s[K  %s%s%s checking %s%ss  %s%s' "$ESC" "$C" "${SPIN_FRAMES[$((SECONDS % ${#SPIN_FRAMES[@]}))]}" "$N" "$D" \
        "$((SECONDS - start))" "$w" "$N" >&3
    fi
    sleep 1
  done
  if [ "$UI" = 1 ]; then printf '\r%s[K  %s%s%s checked %d versions %s(%ss)%s\n' "$ESC" "$G" "$S_OK" "$N" "$n" "$D" "$((SECONDS - start))" "$N" >&3; fi
  wait ${L_PIDS[@]+"${L_PIDS[@]}"} 2>/dev/null || true
}
lookup_wait
need() { # need VAR CURRENT LATEST: VAR_CUR, VAR_LATEST, NEED_VAR=1 when missing or outdated
  printf -v "${1}_CUR" '%s' "$2"; printf -v "${1}_LATEST" '%s' "$3"
  if outdated "$2" "$3"; then printf -v "NEED_$1" 1; else printf -v "NEED_$1" 0; fi
}
for v in NVIM NODE TS; do need "$v" "" ""; printf -v "NEED_$v" 0; done
if [ "$USE_PM" = 0 ]; then
  v="$(first_line "$("$LOCAL_OPT/nvim/bin/nvim" --version 2>/dev/null || true)")"; l="$(lookup_result nvim)"
  case "$l" in v[0-9]*) ;; *) l="" ;; esac
  need NVIM "${v#NVIM }" "$l"
  need NODE "$("$LOCAL_OPT/node/bin/node" -v 2>/dev/null || true)" "$(lookup_result node)"
  v=""; ts_works "$LOCAL_BIN/tree-sitter" && v="v$("$LOCAL_BIN/tree-sitter" --version 2>/dev/null | awk '{print $2}')"
  need TS "$v" "$(lookup_result ts)"
  [ "$INSTALL_NVIM" = 1 ] || { NEED_NVIM=0; NEED_TS=0; } # left as they are, not updated
  [ "$WANT_NODE" = 1 ] || NEED_NODE=0
fi
UV_CUR=""; [ -x "$LOCAL_BIN/uv" ] && UV_CUR="$("$LOCAL_BIN/uv" --version 2>/dev/null | awk '{print $2}' || true)"
UV_LATEST="$(lookup_result uv)"
NEED_UV=0; outdated "$UV_CUR" "$UV_LATEST" && NEED_UV=1
REL_CUR=(); REL_LATEST=(); REL_NEED=()
for i in ${REL_ON[@]+"${REL_ON[@]}"}; do
  IFS='|' read -r nm _ _ _ _ files _ _ <<< "${REL_TOOLS[$i]}"; b="$LOCAL_BIN/${files##* }"
  REL_CUR[i]=""; [ -x "$b" ] && REL_CUR[i]="$("$b" --version 2>&1 | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | head -n 1 || true)"
  REL_LATEST[i]="$(lookup_result "rel_$nm")"
  case "${REL_LATEST[i]}" in [0-9]*) ;; *) REL_CUR[i]="${REL_CUR[i]:+v${REL_CUR[i]}}" ;; esac # written like the release's tag
  REL_NEED[i]=0; outdated "${REL_CUR[i]}" "${REL_LATEST[i]}" && REL_NEED[i]=1
done
SSH_CFG="$HOME/.ssh/config"
NEED_SSHCFG=0
if [ "$SETUP_SSH" = 1 ] && ! grep -qs 'TsshdPath' "$SSH_CFG"; then NEED_SSHCFG=1; fi
PY_CUR=""; [ -x "$LOCAL_BIN/python3" ] && PY_CUR="$("$LOCAL_BIN/python3" --version 2>/dev/null | awk '{print $2}' || true)"
PY_LATEST=""
if [ -n "${PYTHON_VERSION:-}" ]; then PY_LATEST="$PYTHON_VERSION"; else PY_LATEST="$(lookup_result python)"; fi
NEED_PY=0
if [ -z "$PY_CUR" ]; then NEED_PY=1
elif [ -n "${PYTHON_VERSION:-}" ]; then case "$PY_CUR" in "$PYTHON_VERSION"|"$PYTHON_VERSION".*) ;; *) NEED_PY=1 ;; esac
elif outdated "$PY_CUR" "$PY_LATEST"; then NEED_PY=1; fi
DF_CUR="$(cat "$STATE_DIR/version" 2>/dev/null || true)"; DF_LATEST="$(lookup_result dotfiles)"
DF_CUR="${DF_CUR:0:7}"; DF_LATEST="${DF_LATEST:0:7}"
NEED_DOTFILES=0; differs "$DF_CUR" "$DF_LATEST" && NEED_DOTFILES=1
NEED_OMT=0; OMT_UPD=""
if [ "$INSTALL_TMUX" = 1 ]; then
  if [ -d "$OH_MY_TMUX/.git" ]; then OMT_UPD="$(lookup_result omt)"; else NEED_OMT=1; fi
fi
NEED_LAZY=0; [ "$INSTALL_NVIM" = 1 ] && [ ! -d "$DATA_HOME/nvim/lazy/LazyVim" ] && NEED_LAZY=1
PI_DIR="$LOCAL_OPT/pi"; PI_PKG=node_modules/@earendil-works/pi-coding-agent/package.json
PI_OLD="$PI_DIR/node_modules/@mariozechner" # its npm package until 0.73.1, which gets no more versions
pi_version() { # pi_version [FILE]
  sed -n 's/^[[:space:]]*"version": *"\([^"]*\)".*/\1/p' "${1:-$PI_DIR/$PI_PKG}" 2>/dev/null | head -n 1 || true
}
NEED_PI=0; PI_CUR=""; PI_LATEST=""
if [ "$INSTALL_PI" = 1 ]; then
  PI_CUR="$(pi_version)"; [ -n "$PI_CUR" ] || PI_CUR="$(pi_version "$PI_OLD/pi-coding-agent/package.json")"
  PI_LATEST="$(lookup_result pi)"
  outdated "$PI_CUR" "$PI_LATEST" && NEED_PI=1
fi
CODEX_DIR="$LOCAL_OPT/codex"; NEED_CODEX=0; CODEX_CUR=""; CODEX_LATEST=""
codex_version() { "$CODEX_DIR/node_modules/.bin/codex" --version 2>/dev/null | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][^ ]*' | head -n 1 || true; }
if [ "$INSTALL_CODEX" = 1 ]; then
  CODEX_CUR="$(codex_version)"
  CODEX_LATEST="$(lookup_result codex)"
  outdated "$CODEX_CUR" "$CODEX_LATEST" && NEED_CODEX=1
fi
NPM_CUR=(); NPM_LATEST=(); NPM_NEED=()
npm_version() { pi_version "$LOCAL_OPT/$1/node_modules/$1/package.json"; } # npm_version PACKAGE: the installed one
for i in ${NPM_ON[@]+"${!NPM_ON[@]}"}; do
  nm="${NPM_ON[$i]%%|*}"; NPM_CUR[i]="$(npm_version "$nm")"; NPM_LATEST[i]="$(lookup_result "npm_$nm")"
  NPM_NEED[i]=0; outdated "${NPM_CUR[i]}" "${NPM_LATEST[i]}" && NPM_NEED[i]=1
done
NEED_CLAUDE=0; CLAUDE_CUR=""; CLAUDE_LATEST=""; MISS_PLUGINS=""; NEED_MY_SKILLS=0
INSTALLED_PLUGINS=""
if [ "$INSTALL_CLAUDE" = 1 ]; then
  CLAUDE_LATEST="$(lookup_result claude)"
  if has claude; then
    INSTALLED_PLUGINS="$(lookup_result claude_plugins)"
    CLAUDE_CUR="$(claude --version 2>/dev/null | awk '{print $1}' || true)"
    outdated "$CLAUDE_CUR" "$CLAUDE_LATEST" && NEED_CLAUDE=1
  else
    NEED_CLAUDE=1
  fi
  plugin_source() { # plugin_source NAME -> official | knowledge-work | skill
    local e; for e in "${CLAUDE_WORKFLOW_PLUGINS[@]}"; do
      if [ "${e%%|*}" = "$1" ]; then e="${e#*|}"; echo "${e%%|*}"; return; fi
    done; echo official
  }
  plugin_installed() { # plugin_installed NAME
    case "$(plugin_source "$1")" in
      skill) [ -e "$HOME/.claude/skills/$1" ] ;;
      knowledge-work) case "$INSTALLED_PLUGINS" in *"$1@knowledge-work-plugins"*) return 0 ;; esac; return 1 ;;
      *) case "$INSTALLED_PLUGINS" in *"$1@claude-plugins-official"*) return 0 ;; esac; return 1 ;;
    esac
  }
  for p in ${CLAUDE_PLUGINS:-}; do plugin_installed "$p" || MISS_PLUGINS="$MISS_PLUGINS $p"; done
  MISS_PLUGINS="$(echo $MISS_PLUGINS)"
  if [ "$INSTALL_MY_SKILLS" = 1 ]; then
    case "$INSTALLED_PLUGINS" in *"all@$MY_SKILLS_MP"*) { my_skills_json check && my_skills_state; } || NEED_MY_SKILLS=1 ;; *) NEED_MY_SKILLS=1 ;; esac
  fi
fi
DO_CCK=0; NEED_CCK=0; RM_CCK=0
if [ "$INSTALL_MY_SKILLS" = 1 ] && cck_ok; then
  DO_CCK=1; { cck_tool && cck_trigger; } || NEED_CCK=1
elif [ "$MY_SKILLS_CHOSEN" = 0 ] && { cck_tool || cck_trigger; }; then RM_CCK=1; fi
# Spicetify: the CLI and Marketplace follow their latest release, the theme its repository; Spotify is
# themed again when any of them changed, the choice below changed, or Spotify updated itself (xpui.spa is back)
SPICE_EXT=""; SPICE_APPS=""; SPICE_ON="" # chosen: extensions, custom apps, their labels
SPICE_EXT_DROP="popupLyrics.js"; SPICE_APPS_DROP="" # left out (popupLyrics: added by an earlier version, no karaoke)
for e in "${SPICE_ITEMS[@]}"; do
  IFS='|' read -r nm kind lab _ <<< "$e"
  if spice_off "$nm"; then
    if [ "$kind" = app ]; then SPICE_APPS_DROP="$SPICE_APPS_DROP $nm"; else SPICE_EXT_DROP="$SPICE_EXT_DROP $nm"; fi
  else
    if [ "$kind" = app ]; then SPICE_APPS="${SPICE_APPS:+$SPICE_APPS }$nm"; else SPICE_EXT="${SPICE_EXT:+$SPICE_EXT }$nm"; fi
    SPICE_ON="$SPICE_ON, $lab"
  fi
done
SPICE_ON="Catppuccin Mocha$SPICE_ON"
SPICE_STAMP="catppuccin mocha | $SPICE_APPS | $SPICE_EXT" # what an apply sets; kept in $STATE_DIR/spicetify
NEED_SPICE=0; NEED_SPICE_MP=0; NEED_SPICE_THEME=0; NEED_SPICE_APPLY=0; SPICE_THEME_UPD=""; NEED_SPICY=0
SPICE_CUR=""; SPICE_LATEST=""; SPICE_MP_CUR=""; SPICE_MP_LATEST=""
spot_themed() { [ -d "$SPOT_DIR/Apps/xpui" ] && [ ! -f "$SPOT_DIR/Apps/xpui.spa" ] && grep -qs spicetify "$SPOT_DIR/Apps/xpui/index.html"; }
if [ "$INSTALL_SPICETIFY" = 1 ]; then
  SPICE_CUR="$("$SPICE_OPT/spicetify" -v 2>/dev/null | head -n 1 || true)"; SPICE_LATEST="$(lookup_result spicetify)"
  outdated "$SPICE_CUR" "$SPICE_LATEST" && NEED_SPICE=1
  SPICE_MP_CUR="$(cat "$SPICE_CFG/CustomApps/marketplace/.dotfiles-version" 2>/dev/null || true)"
  SPICE_MP_LATEST="$(lookup_result marketplace)"
  spice_off marketplace || { outdated "$SPICE_MP_CUR" "$SPICE_MP_LATEST" && NEED_SPICE_MP=1; }
  if [ -d "$SPICE_THEME/.git" ]; then SPICE_THEME_UPD="$(lookup_result spice_theme)"; [ -z "$SPICE_THEME_UPD" ] || NEED_SPICE_THEME=1
  else NEED_SPICE_THEME=1; fi
  SPICY_NEW="$(lookup_result spicy)"; case "$SPICY_NEW" in *spicy-lyrics*) ;; *) SPICY_NEW="" ;; esac
  if spice_off spicy-lyrics.mjs; then :
  elif [ ! -f "$SPICE_CFG/Extensions/spicy-lyrics.mjs" ] \
     || { [ -n "$SPICY_NEW" ] && [ "$SPICY_NEW" != "$(cat "$SPICE_CFG/Extensions/spicy-lyrics.mjs")" ]; }; then NEED_SPICY=1; fi
  if [ $((NEED_SPICE + NEED_SPICE_MP + NEED_SPICE_THEME + NEED_SPICY)) -gt 0 ] || ! spot_themed \
     || [ "$(cat "$STATE_DIR/spicetify" 2>/dev/null || true)" != "$SPICE_STAMP" ]; then NEED_SPICE_APPLY=1; fi
fi

# ---------- Plan ----------
SYS_PLAN=(); USER_PLAN=()
sys_plan()  { SYS_PLAN+=("$1"$'\t'"$2"); }
user_plan() { USER_PLAN+=("$1"$'\t'"$2"); }
change()    { # change CURRENT LATEST [WHERE]: "new X" or "X -> Y"
  local to="${2:-latest}"
  if [ -n "$1" ]; then printf '%s -> %s' "$1" "$to"; else printf 'new %s' "$to"; fi
  [ -z "${3:-}" ] || printf ', %s' "$3"
}
case "$PM" in
  brew)    PM_CMD="brew install" ;;
  apt-get) PM_CMD="apt-get install" ;;
  pacman)  PM_CMD="pacman -Syu" ;;
  *)       PM_CMD="$PM install" ;;
esac
# macOS: the Homebrew formulae above are your own tools, kept at the latest release as on Linux (pinned
# ones are left alone); brew update ran in the background meanwhile
BREW_UPG=()
if [ -n "$BREW_UPD_PID" ]; then
  step "Updating Homebrew's package list"
  wait "$BREW_UPD_PID" 2>/dev/null && INDEX_FRESH=1; BREW_UPD_PID=""
  step_end
  q=(); inst="$(brew list --formula -1 2>/dev/null || true)"
  for e in "${OS_REQ[@]}" ${OS_OPT[@]+"${OS_OPT[@]}"}; do printf '%s\n' "$inst" | grep -qx "${e%%:*}" && q+=("${e%%:*}"); done
  while read -r n cur new; do
    BREW_UPG+=("$n"); sys_plan "$n" "$(change "$cur" "$new" "brew upgrade")"
  done < <([ ${#q[@]} -eq 0 ] || HOMEBREW_NO_AUTO_UPDATE=1 brew outdated --formula --verbose "${q[@]}" 2>/dev/null \
             | sed -n 's/^\([^ ]*\) (\([^),]*\)[^)]*) < \([^ ]*\)$/\1 \2 \3/p')
  [ ${#BREW_UPG[@]} -eq 0 ] || { NEED_OS=1; NEED_SYS=1; }
fi
BREW_INFO=""
if [ "$PM" = brew ] && has brew && [ $((${#MISS_REQ[@]} + ${#MISS_OPT[@]})) -gt 0 ]; then
  BREW_INFO="$(brew info ${MISS_REQ[@]+"${MISS_REQ[@]}"} ${MISS_OPT[@]+"${MISS_OPT[@]}"} 2>/dev/null || true)"
fi
if [ "$NEED_OS" = 1 ]; then
  [ "$NEED_BREW" = 1 ] && sys_plan "Homebrew" "new, in /opt/homebrew (or /usr/local), asks for your password (sudo) once"
  if [ "$INDEX_FRESH" = 0 ]; then
    case "$PM" in
      apt-get) sys_plan "package index" "apt-get update (refresh only, nothing upgraded)" ;;
      zypper)  sys_plan "package index" "zypper refresh (refresh only, nothing upgraded)" ;;
      brew)    [ "$NEED_BREW" = 0 ] && sys_plan "package index" "brew update (refreshes Homebrew itself, nothing upgraded)" ;;
    esac
  fi
  for p in ${MISS_REQ[@]+"${MISS_REQ[@]}"}; do v="$(pkg_version "$p")"; sys_plan "$p" "new ${v:-(version from the package index)}, $PM_CMD"; done
  for p in ${MISS_OPT[@]+"${MISS_OPT[@]}"}; do v="$(pkg_version "$p")"; sys_plan "$p" "new ${v:-(version from the package index)}, $PM_CMD, optional"; done
fi
OS_ID=""; [ -r /etc/os-release ] && OS_ID="$(. /etc/os-release && echo "${ID:-}")"
case "$PM" in
  brew)    DOCKER_HOW="Docker Desktop, brew install --cask (open it once to finish the setup)" ;;
  apt-get) DOCKER_HOW="Docker Engine + Compose, from download.docker.com (get.docker.com)" ;;
  dnf|yum) if [ "$OS_ID" = fedora ] || [ "$PM" = yum ]; then DOCKER_HOW="Docker Engine + Compose, from download.docker.com (get.docker.com)"
           else DOCKER_HOW="Docker Engine + Compose, from download.docker.com (docker-ce repo)"; fi ;;
  pacman)  DOCKER_HOW="Docker Engine + Compose, pacman -Syu docker docker-compose docker-buildx" ;;
  zypper)  DOCKER_HOW="Docker Engine + Compose, zypper install docker docker-compose" ;;
esac
NEED_DOCKER=0; NEED_DOCKER_GROUP=0
if [ "$DOCKER_TODO" = install ]; then
  NEED_DOCKER=1; NEED_SYS=1; sys_plan "Docker" "new, $DOCKER_HOW"
  [ "$OS" = Linux ] && [ "$(id -u)" -ne 0 ] && NEED_DOCKER_GROUP=1
elif [ "$DOCKER_TODO" = group ]; then
  NEED_DOCKER_GROUP=1; NEED_SYS=1
fi
NEED_TSC=0; NEED_TSC_APP=0; TSC_HOW=""; NEED_TSC_USER=0; TSC_U_CUR=""; TSC_U_LATEST=""
if [ "$INSTALL_TAILSCALE" = 1 ] && [ "$TSC_MODE" = user ]; then
  TSC_U_CUR="$("$TSC_DATA/bin/tailscale" version 2>/dev/null | head -n 1 || true)"
  TSC_U_LATEST="$(lookup_result tailscale)"
  if outdated "$TSC_U_CUR" "$TSC_U_LATEST"; then
    NEED_TSC_USER=1; user_plan "Tailscale" "$(change "$TSC_U_CUR" "$TSC_U_LATEST" "~/.local/share/tailscale, userspace mode (no sudo)")"
  fi
elif [ "$INSTALL_TAILSCALE" = 1 ] && [ -z "$TSC_CLI" ] && [ "$PM" = brew ] && [ "$TAILSCALE_SSH" != 1 ]; then
  NEED_TSC_APP=1; TSC_GUI=1; NEED_SYS=1; sys_plan "Tailscale" "new, the app, brew install --cask, asks for your password (sudo)"
elif [ "$INSTALL_TAILSCALE" = 1 ] && [ -z "$TSC_CLI" ]; then # on macOS only this one can be a Tailscale SSH server
  case "$PM" in
    brew)       TSC_HOW="brew install tailscale, tailscaled started at boot (sudo brew services)" ;;
    pacman)     TSC_HOW="$PM_CMD tailscale, tailscaled started at boot" ;;
    *)          TSC_HOW="from pkgs.tailscale.com (tailscale.com/install.sh), tailscaled started at boot" ;;
  esac
  NEED_TSC=1; NEED_SYS=1; sys_plan "Tailscale" "new, $TSC_HOW"
fi
ARCH_UPG=0; [ "$PM" = pacman ] && { [ "$NEED_OS" = 1 ] || [ "$NEED_DOCKER" = 1 ] || [ "$NEED_TSC" = 1 ]; } && ARCH_UPG=1
[ "$ARCH_UPG" = 1 ] && sys_plan "system upgrade" "pacman -Syu: Arch supports installing only on an up-to-date system"
[ "$SPOT_FIX" = 1 ] && { NEED_SYS=1; sys_plan "Spotify's folder" "give $SPOT_DIR to $(id -un) (owner, not writable for others), so Spicetify can change it (again after each Spotify update)"; }
NEED_KARA=0; RM_KARA=0; RM_KARA_KEY=0
if [ "$INSTALL_KARABINER" = 1 ]; then
  [ -d "$KARA_APP" ] || { NEED_KARA=1; NEED_SYS=1; sys_plan "Karabiner-Elements" "new, brew install --cask, asks for your password (sudo)"; }
  kara_has "$KARA_RULE" || user_plan "Karabiner rule" "new, Caps Lock switches English / Chinese, held it is Hyper (~/.config/karabiner/karabiner.json)"
  { [ "$NEED_BREW" = 0 ] && kara_key check 2>/dev/null; } || user_plan "Keyboard shortcut" "\"Select the previous input source\" on, F18 (what Caps Lock sends)"
elif [ "$OS" = Darwin ] && [ "$KARA_OFF" = 1 ]; then
  if kara_has "$KARA_RULE" "${KARA_OLD[@]}"; then RM_KARA=1; user_plan "Karabiner rule" "removed from ~/.config/karabiner/karabiner.json; the app stays"; fi
  if [ -f "$KARA_KEY_WAS" ]; then RM_KARA_KEY=1; user_plan "Keyboard shortcut" "\"Select the previous input source\" back to what it was"; fi
fi
[ "$NEED_DOCKER_GROUP" = 1 ] && sys_plan "docker group" "add $(id -un), to run docker without sudo (takes effect at your next login)"
NPM_FIX=0
if [ "$(id -u)" -ne 0 ] && [ -d "$HOME/.npm" ] && [ -n "$(find "$HOME/.npm" ! -user "$(id -u)" -print 2>/dev/null | head -n 1 || true)" ]; then
  NPM_FIX=1; NEED_SYS=1
  sys_plan "~/.npm" "has files owned by root (from an earlier sudo npm): sudo chown them back to you"
fi
if [ "$NVIM_REPO" = neovim/neovim ]; then NVIM_WHERE="~/.local/opt/nvim"; else NVIM_WHERE="~/.local/opt/nvim (build for glibc $GLIBC_VER)"; fi
[ "$NEED_NVIM" = 1 ]     && user_plan "Neovim" "$(change "$NVIM_CUR" "$NVIM_LATEST" "$NVIM_WHERE")"
[ "$NEED_NODE" = 1 ]     && user_plan "Node.js (LTS)" "$(change "$NODE_CUR" "$NODE_LATEST" "~/.local/opt/node")"
[ "$NEED_TS" = 1 ]       && user_plan "tree-sitter CLI" "$(change "$TS_CUR" "$TS_LATEST" "~/.local/opt/tree-sitter-cli")"
[ "$NEED_UV" = 1 ]       && user_plan "uv" "$(change "$UV_CUR" "$UV_LATEST" "~/.local/bin")"
for i in ${REL_ON[@]+"${REL_ON[@]}"}; do
  IFS='|' read -r _ label _ _ _ _ _ note <<< "${REL_TOOLS[$i]}"
  [ "${REL_NEED[i]}" = 0 ] || user_plan "$label" "$(change "${REL_CUR[i]}" "${REL_LATEST[i]}" "~/.local/bin${note:+ ($note)}")"
done
[ "$NEED_SSHCFG" = 1 ] && user_plan "~/.ssh/config" "a Host * block at the end: TsshdPath ~/.local/bin/tsshd (for tssh --udp)"
[ "$NEED_PY" = 1 ]       && user_plan "Python" "$(change "$PY_CUR" "$PY_LATEST" "with uv, python3 in ~/.local/bin")"
[ "$NEED_DOTFILES" = 1 ] && user_plan "dotfiles" "$(change "$DF_CUR" "$DF_LATEST" "copied into $DF_WHERE")"
[ "$NEED_OMT" = 1 ]      && user_plan "Oh my tmux!" "new, latest commit"
if [ -n "$OMT_UPD" ]; then set -- $OMT_UPD; user_plan "Oh my tmux!" "$1 -> $2 ($3 new commits)"; fi
[ "$NEED_LAZY" = 1 ]     && user_plan "nvim plugins" "new, LazyVim, LSP servers, formatters, parsers (latest)"
[ "$NEED_SPICE" = 1 ]    && user_plan "Spicetify" "$(change "$SPICE_CUR" "$SPICE_LATEST" "~/.local/opt/spicetify, its own update check off")"
[ "$NEED_SPICE_MP" = 1 ] && user_plan "Spicetify Marketplace" "$(change "$SPICE_MP_CUR" "$SPICE_MP_LATEST" "~/.config/spicetify/CustomApps")"
if [ "$NEED_SPICE_THEME" = 1 ]; then
  if [ -n "$SPICE_THEME_UPD" ]; then set -- $SPICE_THEME_UPD; user_plan "Catppuccin for Spotify" "$1 -> $2 ($3 new commits)"
  else user_plan "Catppuccin for Spotify" "new, latest commit, Mocha"; fi
fi
[ "$NEED_SPICY" = 1 ]    && user_plan "Spicy Lyrics" "new, ~/.config/spicetify/Extensions: karaoke lyrics, also in a floating window (it updates itself)"
[ "$NEED_SPICE_APPLY" = 1 ] && user_plan "Spotify" "themed with Spicetify: $SPICE_ON"
[ "$NEED_PI" = 1 ]       && user_plan "pi" "$(change "$PI_CUR" "$PI_LATEST" "~/.local/opt/pi")"
[ "$NEED_CODEX" = 1 ]    && user_plan "Codex" "$(change "$CODEX_CUR" "$CODEX_LATEST" "~/.local/opt/codex")"
for i in ${NPM_ON[@]+"${!NPM_ON[@]}"}; do
  IFS='|' read -r nm lab _ <<< "${NPM_ON[$i]}"
  [ "${NPM_NEED[i]}" = 0 ] || user_plan "$lab" "$(change "${NPM_CUR[i]}" "${NPM_LATEST[i]}" "~/.local/opt/$nm")"
done
[ "$NEED_CLAUDE" = 1 ]   && user_plan "Claude Code" "$(change "$CLAUDE_CUR" "$CLAUDE_LATEST" "~/.local/bin")"
if [ -n "$MISS_PLUGINS" ]; then
  n=0; for p in $MISS_PLUGINS; do n=$((n + 1)); done
  user_plan "Claude plugins" "new $n, ${MISS_PLUGINS// /, }"
fi
[ "$NEED_MY_SKILLS" = 1 ] && user_plan "My Claude skills" "$MY_SKILLS_REPO, every plugin in it, auto-update on"
[ "$NEED_CCK" = 1 ] && user_plan "cck" "restarts idle Claude Code sessions after a $MY_SKILLS_MP update (uv tool, systemd user units)"
[ "$RM_CCK" = 1 ] && user_plan "cck" "My Claude skills off: cck trigger remove, uv tool uninstall cck"
NEED_CLAUDE_ATTR=0; NEED_CLAUDE_PUSH=0; NEED_CLAUDE_AUTO=0; NEED_GIT_HOOK=0; RM_GIT_HOOK=0
GIT_HOOKS="$STATE_DIR/git/hooks"
if [ "$INSTALL_CLAUDE" = 1 ]; then
  if ! grep -qs '"attribution"' "$CLAUDE_SETTINGS" || ! grep -qs '"sessionUrl"' "$CLAUDE_SETTINGS"; then
    NEED_CLAUDE_ATTR=1
    user_plan "Claude settings" "no Co-Authored-By / Claude-Session in commits, no attribution in PRs"
  fi
  for k in agentPushNotifEnabled inputNeededNotifEnabled; do grep -qs "\"$k\"" "$CLAUDE_SETTINGS" "$HOME/.claude.json" || NEED_CLAUDE_PUSH=1; done
  [ "$NEED_CLAUDE_PUSH" = 1 ] && user_plan "Claude settings" "phone notifications on: when Claude is done and when it needs you (with Remote Control)"
fi
if [ "$INSTALL_CLAUDE" = 1 ]; then
  if [ "$CLAUDE_AUTO_MODE" = 1 ]; then
    grep -qsF "\"$CLAUDE_AUTO_ENV\"" "$CLAUDE_SETTINGS" || { NEED_CLAUDE_AUTO="set"; user_plan "Claude auto mode" "trusts every Git repository (autoMode.environment in ~/.claude/settings.json)"; }
  elif grep -qsF "$CLAUDE_AUTO_START" "$CLAUDE_SETTINGS"; then
    NEED_CLAUDE_AUTO=remove; user_plan "Claude auto mode" "no longer trusts every Git repository (the entry leaves ~/.claude/settings.json)"
  fi
fi
# ntfy pushes were dropped: the Claude app pushes instead (needs Remote Control), and the
# notify-when-needed plugin of My Claude skills tells Claude when. Hooks an older install added go.
NTFY_HOOK="$STATE_DIR/claude-ntfy.js"; NEED_NTFY_HOOK=0
if [ "$INSTALL_CLAUDE" = 1 ] && grep -qs 'claude-ntfy.js' "$CLAUDE_SETTINGS"; then
  NEED_NTFY_HOOK=1
  user_plan "ntfy" "removed (the Claude app pushes instead): its hooks leave ~/.claude/settings.json"
fi
if [ "$INSTALL_CLAUDE" = 1 ]; then
  v="$(gitg config --global core.hooksPath 2>/dev/null || true)"
  if [ "$CLAUDE_GIT_HOOK" = 0 ]; then
    if [ "$v" = "$GIT_HOOKS" ]; then # only ours is taken away
      RM_GIT_HOOK=1; user_plan "git commit-msg hook" "removed: git config --global --unset core.hooksPath"
    fi
  elif [ -z "$v" ]; then
    NEED_GIT_HOOK=1
    user_plan "git commit-msg hook" "remove Claude and Codex co-author lines from every commit (git config --global core.hooksPath)"
  elif [ "$v" != "$GIT_HOOKS" ]; then
    warn "git core.hooksPath is already set to $v; not adding the hook that removes Claude and Codex co-author lines"
  fi
fi
NEED_GHOSTTY=0
if [ "$USE_GHOSTTY" = 1 ] && [ ! -d /Applications/Ghostty.app ]; then
  NEED_GHOSTTY=1
  user_plan "Ghostty" "new, brew install --cask (terminal that shows images in nvim)"
fi
TERM_UPD=() # "Name|/Applications/X.app|current|latest|zip url"
TERM_NEXT=(); NEED_TERM_UPD=0
for t in "Ghostty|/Applications/Ghostty.app|ghostty_app|ghostty|Ghostty > Check for Updates..." \
         "iTerm2|/Applications/iTerm.app|iterm_app|iTerm2|iTerm2 > Check for Updates..."; do
  IFS='|' read -r name app key proc menu <<< "$t"
  r="$(lookup_result "$key")"; [ -n "$r" ] && [ -d "$app" ] || continue
  latest="${r%% *}"; url="${r#* }"
  cur="$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null || true)"
  [ -n "$cur" ] && ver_lt "$cur" "$latest" || continue
  if pgrep -xq "$proc"; then
    warn "$name $latest is out (you have $cur); it is open, so update it from its menu: $menu"
    TERM_NEXT+=("Update $name to $latest: $menu (it restarts $name)")
  elif [ -w "$(dirname "$app")" ] && [ -w "$app" ]; then
    TERM_UPD+=("$name|$app|$cur|$latest|$url"); NEED_TERM_UPD=1
    user_plan "$name" "$(change "$cur" "$latest" "official download, replaces $app")"
  else
    warn "$name $latest is out (you have $cur); $app is not writable for you, so update it from its menu: $menu"
  fi
done
FONT_DIR="$DATA_HOME/fonts/JetBrainsMonoNerdFont" # Linux
font_installed() {
  local f
  for f in "$HOME"/Library/Fonts/JetBrainsMonoNerdFont* /Library/Fonts/JetBrainsMonoNerdFont* "$FONT_DIR"; do [ -e "$f" ] && return 0; done
  has fc-list && fc-list : family 2>/dev/null | grep -i 'JetBrainsMono Nerd' >/dev/null
}
NEED_FONT=0; FONT_VER=""
if [ "$want_font" = 1 ] && ! font_installed; then
  NEED_FONT=1
  if [ "$PM" = brew ]; then
    user_plan "JetBrainsMono Nerd Font" "new, brew install --cask (icons in nvim)"
  else
    FONT_VER="$(lookup_result font)"
    user_plan "JetBrainsMono Nerd Font" "new ${FONT_VER:-latest}, ~/.local/share/fonts (icons in nvim)"
  fi
fi
ITERM_PROFILES="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
ITERM_GUID="3d9b7f2a-6c1e-4b8e-9f2d-5e7a0c1d2b3f"
NEED_ITERM=0
if [ "$USE_ITERM" = 1 ] && [ ! -f "$ITERM_PROFILES/dotfiles.json" ]; then
  NEED_ITERM=1
  user_plan "iTerm2 profile" "Catppuccin Mocha, Nerd Font, Option as Alt; set as default, clipboard access on"
fi
NEED_ITERM_THEME=0
if [ "$USE_ITERM" = 1 ] && ! defaults read com.googlecode.iterm2 TabStyleWithAutomaticOption >/dev/null 2>&1; then
  NEED_ITERM_THEME=1
  user_plan "iTerm2 theme" "Minimal (title bar in the terminal's colour)"
fi
plan_rows() {
  local r name d sym ver rest wn=0 wv=0 i room
  local -a SY=() NA=() VE=() RE=()
  for r in "$@"; do
    name="${r%%$'\t'*}"; d="${r#*$'\t'}"; sym="$C$S_DOT$N"; ver=""; rest="$d"
    case "$d" in
      "new, "*) sym="$G$S_NEW$N"; rest="${d#new, }" ;;
      "new "*)  sym="$G$S_NEW$N"; d="${d#new }"; ver="${d%%, *}"; rest=""; [ "$ver" != "$d" ] && rest="${d#*, }" ;;
      *" -> "*) sym="$Y$S_UP$N"; ver="${d%%, *}"; rest=""; [ "$ver" != "$d" ] && rest="${d#*, }"
                ver="${ver/ -> / $S_TO }" ;;
    esac
    SY+=("$sym"); NA+=("$name"); VE+=("$ver"); RE+=("$rest")
    [ ${#name} -gt "$wn" ] && wn=${#name}
    [ ${#ver} -gt "$wv" ] && wv=${#ver}
  done
  for i in "${!NA[@]}"; do
    room=$((COLS - wn - wv - 10)); [ "$room" -gt 0 ] || room=0
    rest="${RE[$i]}"; [ "$UI" = 1 ] && [ ${#rest} -gt "$room" ] && rest="${rest:0:$((room > ${#S_ELL} ? room - ${#S_ELL} : 0))}$S_ELL"
    printf '    %s %-*s  %s%s%*s%s  %s%s%s\n' "${SY[$i]}" "$wn" "${NA[$i]}" "$B" "${VE[$i]}" $((wv - ${#VE[$i]})) "" "$N" "$D" "$rest" "$N" >&3
  done
}
SYS_WHO="for every user"
case "$SUDO_OK" in
  0) SYS_HOW="no sudo here: not changed, ask an admin" ;;
  1) if [ "$PM" = brew ]; then
       SYS_HOW="Homebrew"
       if [ "$NPM_FIX" = 1 ]; then
         if [ "${NO_SUDO:-0}" = 1 ]; then SYS_HOW="Homebrew; ~/.npm not changed (NO_SUDO=1)"
         else SYS_HOW="Homebrew; sudo, asks for your password, for ~/.npm"; fi
       fi
     elif [ "$(id -u)" -eq 0 ]; then SYS_HOW="as root"
     else SYS_HOW="sudo"; fi ;;
  *) SYS_HOW="sudo, asks for your password" ;;
esac
# the plan, on the terminal or (plain, uncut) in the log
if [ ${#SYS_PLAN[@]} -eq 0 ] && [ ${#USER_PLAN[@]} -eq 0 ]; then
  printf '\n  %s%s%s Everything is installed and up to date %s(the config files are still synced)%s\n\n' "$G" "$S_OK" "$N" "$D" "$N" >&3
else
  printf '\n' >&3
  if [ ${#SYS_PLAN[@]} -gt 0 ]; then
    h="$SYS_HOW"; [ "$SUDO_OK" = 0 ] && h="$R$h$N"
    printf '  %sSystem%s %s%s %s, %s%s\n' "$B" "$N" "$D" "$S_DOT" "$SYS_WHO" "$h" "$N" >&3
    plan_rows "${SYS_PLAN[@]}"
  fi
  if [ ${#USER_PLAN[@]} -gt 0 ]; then
    printf '  %sYou%s %s%s only %s, in ~, no sudo%s\n' "$B" "$N" "$D" "$S_DOT" "$(id -un)" "$N" >&3
    plan_rows "${USER_PLAN[@]}"
  fi
  if [ "$ARCH_UPG" = 1 ]; then r="On Arch, installing a package upgrades the system first"; elif [ "$PM" = brew ]; then r="Other Homebrew packages are kept as they are"
  else r="Installed OS packages are kept as they are"; fi
  printf '\n  %s%s; your own tools follow the latest release.%s\n' "$D" "$r" "$N" >&3
fi
if [ $((${#SYS_PLAN[@]} + ${#USER_PLAN[@]})) -gt 0 ] && [ "$HAS_TTY" = 1 ] && [ "${ASSUME_YES:-0}" != 1 ]; then
  ask_yn "${TB}Install?${TN}" no || { printf '\n  Nothing changed.\n' >/dev/tty; exit 0; }
fi
RUN_T0="$SECONDS"
DONE=(); SYS_DONE=(); FAILED=()
did()     { DONE+=("$*"); }
sys_did() { SYS_DONE+=("$*"); }
failed() { # on a terminal it is shown under its step, and again in the summary
  FAILED+=("$*"); STEP_BAD=1
  if [ "$UI" = 1 ] && [ -n "$STEP_LABEL" ]; then STEP_MSGS+=("${Y}not installed: $*"); printf '!! not installed: %s\n' "$*" >&2
  else warn "not installed: $*"; fi
}

# ---------- OS packages ----------
# sudo's password, when any step needs it, is asked now, not halfway through the install
BREW_SUDO_OFF=0; [ "$PM" = brew ] && [ "${NO_SUDO:-0}" = 1 ] && BREW_SUDO_OFF=1
SUDO_EARLY=0
[ "$NEED_SYS" = 1 ] && [ "$SUDO_OK" = 2 ] && SUDO_EARLY=1
[ "$TSC_CONNECT" = 1 ] && [ "$TSC_MODE" = system ] && [ "$TSC_GUI" = 0 ] && [ "$(id -u)" -ne 0 ] && [ "$SUDO_OK" != 0 ] && SUDO_EARLY=1
[ "$PM" = brew ] && [ "$BREW_SUDO_OFF" = 0 ] && { [ "$NPM_FIX" = 1 ] || [ "$NEED_TSC" = 1 ] || [ "$SPOT_FIX" = 1 ]; } && SUDO_EARLY=1
if [ "$SUDO_EARLY" = 1 ] && [ "$(id -u)" -ne 0 ]; then
  if ! sudo -n true 2>/dev/null && [ "$HAS_TTY" = 1 ]; then
    if [ "$UI" = 1 ]; then printf '  %ssudo is used only for the system changes listed above%s\n' "$D" "$N" >&3; fi
    sudo -v </dev/tty >&3 2>&4 || true
  fi
  if sudo -n true 2>/dev/null; then # kept valid until the install ends
    SUDO_OK=1
    ( while kill -0 $$ 2>/dev/null; do sudo -n -v 2>/dev/null || true; sleep 50; done ) >/dev/null 2>&1 3>&- 4>&- &
  elif [ "$SUDO_OK" = 2 ]; then SUDO_OK=0; fi
fi
pm_add() { # pm_add PACKAGE...
  case "$PM" in
    brew)    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_UPGRADE=1 \
               HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 brew install "$@" ;;
    apt-get) sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-upgrade "$@" ;;
    dnf)     sudo dnf install -y --nobest "$@" ;;
    yum)     sudo yum install -y "$@" ;;
    pacman)  sudo pacman -Syu --noconfirm --needed "$@" ;; # Arch: no partial upgrades (-Sy without -u)
    zypper)  sudo zypper --non-interactive install "$@" ;;
  esac
}
if [ "$ARCH_UPG" = 1 ] && [ "$SUDO_OK" = 1 ]; then
  step "Upgrading the system (pacman -Syu)"
  if sudo pacman -Syu --noconfirm; then sys_did "system upgrade (pacman -Syu)"
  else die "the system upgrade (pacman -Syu) failed (see above); nothing else was installed"; fi
fi
if [ "$NEED_OS" = 1 ] && [ "$SUDO_OK" = 1 ]; then
  if [ "$NEED_BREW" = 1 ]; then
    step "Installing Homebrew"
    on_screen sudo -v || die "Homebrew needs an admin account and its password (sudo) to install"
    fetch https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh "$TMP/brew-install.sh"
    on_screen env NONINTERACTIVE=1 bash "$TMP/brew-install.sh" || die "the Homebrew installer failed (see above)"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)"; done
    sys_did "Homebrew"
  fi
  if [ "$INDEX_FRESH" = 0 ] && [ "$PM" != pacman ]; then
    step "Updating the package index"
    case "$PM" in
      apt-get) sudo apt-get update || true ;;
      zypper)  sudo zypper --non-interactive refresh || true ;;
      brew)    # started in the background before the plan (quietly: it lists every new formula)
               if [ -n "$BREW_UPD_PID" ]; then wait "$BREW_UPD_PID" 2>/dev/null || warn "brew update failed, installing with the current package list"
               else brew update --quiet >/dev/null 2>&1 || warn "brew update failed, installing with the current package list"; fi ;;
    esac
  fi
  if [ "$PM" = brew ] && has xcodebuild && xcode-select -p 2>/dev/null | grep -q '\.app/'; then
    xcodebuild -license check >/dev/null 2>&1 \
      || die "accept the Xcode license first: sudo xcodebuild -license accept   (then run this again)"
  fi
  step "Installing OS packages"
  if [ ${#MISS_REQ[@]} -gt 0 ]; then
    doing "" "$INSTALL_LOG"
    if ! pm_add "${MISS_REQ[@]}"; then
      die "could not install OS packages: ${MISS_REQ[*]}"
    fi
    for p in "${MISS_REQ[@]}"; do sys_did "$p $(pkg_installed_version "$p")"; done
  fi
  n=0; for p in ${MISS_OPT[@]+"${MISS_OPT[@]}"}; do
    n=$((n + 1)); : > "$TMP/os-pkg.log"; doing "$p $n/${#MISS_OPT[@]}" "$TMP/os-pkg.log"
    if pm_add "$p" > "$TMP/os-pkg.log" 2>&1; then sys_did "$p $(pkg_installed_version "$p")"
    else failed "$p (optional OS package, not available)"; fi
  done
  n=0; for p in ${BREW_UPG[@]+"${BREW_UPG[@]}"}; do
    n=$((n + 1)); : > "$TMP/brew-upgrade.log"; doing "updating $p $n/${#BREW_UPG[@]}" "$TMP/brew-upgrade.log"
    v="$(pkg_installed_version "$p")"
    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew upgrade --formula "$p" > "$TMP/brew-upgrade.log" 2>&1 || true
    if [ "$(pkg_installed_version "$p")" != "$v" ]; then sys_did "$p $(pkg_installed_version "$p") (was $v)"
    else cat "$TMP/brew-upgrade.log" >&2; failed "$p (brew upgrade $p: $(last_line "$TMP/brew-upgrade.log"))"; fi
  done
  hash -r
elif [ "$NEED_OS" = 1 ]; then
  missing="${MISS_REQ[*]:-}"
  for c in git tar; do has "$c" || die "missing required tool: $c (ask an admin to install it)"; done
  has curl || has wget || die "missing required tool: curl (ask an admin to install it)"
  [ -z "$missing" ] || warn "missing OS packages: $missing (ask an admin to install them; related features will not work)"
fi

# ---------- Docker (asked at the start) ----------
sys_result() { # sys_result OK NAME LOG HOW VERSION-CMD...: record a system install, or show why it failed
  local ok="$1" name="$2" log="$3" how="$4" v; shift 4; hash -r
  if [ "$ok" = 1 ]; then
    v="$("$@" 2>/dev/null | head -n 1 | grep -o '[0-9][0-9.]*[0-9]' | head -n 1 || true)"; sys_did "$name${v:+ $v}"
  else tail -n 15 "$log" >&2 || true; failed "$name ($how)"; return 1; fi
}
if { [ "$NEED_DOCKER" = 1 ] || [ "$NEED_DOCKER_GROUP" = 1 ]; } && [ "$SUDO_OK" != 1 ]; then failed "Docker (needs sudo, which was not given)"; fi
if [ "$NEED_DOCKER" = 1 ] && [ "$SUDO_OK" = 1 ]; then
  step "Installing Docker"
  # shellcheck disable=SC2024 # the log is written as this user, on purpose
  get_docker() { fetch_once https://get.docker.com "$TMP/get-docker.sh" && sudo sh "$TMP/get-docker.sh" > "$TMP/docker.log" 2>&1; }
  docker_ok=0
  case "$PM" in
    brew)
      if on_screen env HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask docker-desktop \
         || on_screen env HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask docker; then docker_ok=1; fi ;;
    apt-get|yum)
      if get_docker; then docker_ok=1
      elif [ "$PM" = apt-get ] && pm_add docker.io >> "$TMP/docker.log" 2>&1; then
        pm_add docker-compose-v2 >/dev/null 2>&1 || pm_add docker-compose >/dev/null 2>&1 || true; docker_ok=1
      fi ;;
    dnf)
      if [ "$OS_ID" = fedora ]; then get_docker && docker_ok=1
      else # RHEL, Rocky, Alma, CentOS Stream: Docker's CentOS repository
        { sudo dnf install -y dnf-plugins-core \
          && sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo \
          && sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; } \
          > "$TMP/docker.log" 2>&1 && docker_ok=1
      fi ;;
    pacman) pm_add docker docker-compose docker-buildx > "$TMP/docker.log" 2>&1 && docker_ok=1 ;;
    zypper) pm_add docker docker-compose > "$TMP/docker.log" 2>&1 && docker_ok=1 ;;
  esac
  if sys_result "$docker_ok" Docker "$TMP/docker.log" "$DOCKER_HOW" docker --version; then
    if [ "$OS" = Linux ]; then
      if [ -d /run/systemd/system ]; then sudo systemctl enable --now docker >/dev/null 2>&1 || warn "could not start Docker (systemctl status docker)"
      else DOCKER_NO_SERVICE=1; fi
    fi
  else NEED_DOCKER_GROUP=0; fi
fi
if [ "$NEED_DOCKER_GROUP" = 1 ] && [ "$SUDO_OK" = 1 ]; then
  me="$(id -un)"
  getent group docker >/dev/null 2>&1 || sudo groupadd docker >/dev/null 2>&1 || true
  if sudo usermod -aG docker "$me" || sudo addgroup "$me" docker || sudo gpasswd -a "$me" docker; then
    sys_did "docker group: added $me (log out and back in, or run newgrp docker)"
    DOCKER_RELOGIN=1
  else failed "docker group (sudo usermod -aG docker $me)"; fi
fi

# ---------- Tailscale (asked at the start; connected at the end) ----------
TSC_NO_SERVICE=0
if [ "$NEED_TSC" = 1 ] && [ "$SUDO_OK" != 1 ]; then failed "Tailscale (needs sudo, which was not given)"; fi
if [ "$NEED_TSC" = 1 ] && [ "$SUDO_OK" = 1 ]; then
  step "Installing Tailscale"
  tsc_ok=0
  case "$PM" in
    brew|pacman) pm_add tailscale > "$TMP/tailscale.log" 2>&1 && tsc_ok=1 ;;
    *) # shellcheck disable=SC2024 # the log is written as this user, on purpose
       fetch_once https://tailscale.com/install.sh "$TMP/tailscale-install.sh" \
         && sudo sh "$TMP/tailscale-install.sh" > "$TMP/tailscale.log" 2>&1 && tsc_ok=1 ;;
  esac
  hash -r; has tailscale || tsc_ok=0
  if sys_result "$tsc_ok" Tailscale "$TMP/tailscale.log" "$TSC_HOW" tailscale version; then
    TSC_CLI="$(command -v tailscale)"
    if [ "$PM" = brew ]; then
      { [ "$BREW_SUDO_OFF" = 0 ] && on_screen sudo brew services start tailscale; } || TSC_NO_SERVICE=1
    elif [ -d /run/systemd/system ]; then sudo systemctl enable --now tailscaled >/dev/null 2>&1 || TSC_NO_SERVICE=1
    else TSC_NO_SERVICE=1; fi
  fi
fi
if [ "$NEED_TSC_APP" = 1 ]; then
  step "Installing the Tailscale app"
  # brew asks for the password itself, as for Karabiner-Elements
  if [ "$BREW_SUDO_OFF" = 0 ] && on_screen env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew install --cask tailscale-app && [ -x "$TSC_APP" ]; then
    TSC_CLI="$TSC_APP"; v="$(defaults read /Applications/Tailscale.app/Contents/Info CFBundleShortVersionString 2>/dev/null || true)"; sys_did "Tailscale app${v:+ $v}"
  else failed "Tailscale (brew install --cask tailscale-app)"; TSC_GUI=0; fi
fi
if [ "$NPM_FIX" = 1 ]; then
  step "Giving ~/.npm back to you"
  if [ "$SUDO_OK" = 1 ] && [ "$BREW_SUDO_OFF" = 0 ] && on_screen sudo chown -R "$(id -u):$(id -g)" "$HOME/.npm"; then
    sys_did "~/.npm belongs to you again (npm and Mason can write to it)"
  else
    failed "npm cache ~/.npm is owned by root, so npm-based LSP servers fail (run: sudo chown -R $(id -un) ~/.npm)"
  fi
fi
if [ "$SPOT_FIX" = 1 ]; then
  step "Letting Spicetify change Spotify"
  # owned by you, not writable for a group: a shared primary group (staff on macOS, users) would let other
  # accounts change code that Spotify runs as you
  u="$(id -un)"
  if [ "$SUDO_OK" = 1 ] && [ "$BREW_SUDO_OFF" = 0 ] && on_screen sudo chown "$u" "$SPOT_DIR" && sudo chown -R "$u" "$SPOT_DIR/Apps" \
     && sudo chmod u+w,go-w "$SPOT_DIR" && sudo chmod -R u+w,go-w "$SPOT_DIR/Apps" && spot_writable && ! spot_loose; then
    sys_did "Spotify's folder: owned by $u ($SPOT_DIR)"
  else
    failed "Spicetify (Spotify's folder $SPOT_DIR is not writable for you; needs sudo)"; NEED_SPICE_APPLY=0
  fi
fi
KARA_KEY=""; KARA_NEW=0 # installed, or the rule added, in this run: what is left to do by hand is listed under Next
if [ "$NEED_KARA" = 1 ]; then
  step "Installing Karabiner-Elements"
  # brew asks for the password itself: it drops a sudo that is already open when it starts
  if on_screen env HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 brew install --cask karabiner-elements && [ -d "$KARA_APP" ]; then
    v="$(defaults read "$KARA_APP/Contents/Info" CFBundleShortVersionString 2>/dev/null || true)"
    sys_did "Karabiner-Elements${v:+ $v}"; KARA_NEW=1
  else failed "Karabiner-Elements (brew install --cask karabiner-elements)"; INSTALL_KARABINER=0; fi # no rule without the app
fi
if ! has fd && has fdfind; then ln -sf "$(command -v fdfind)" "$LOCAL_BIN/fd"; fi
LAZY_LOCK="$DATA_HOME/nvim/lazy-lock.json"
lock_commits() { [ -f "$1" ] && sed -n 's/^ *"\([^"]*\)": *{.*"commit": *"\([0-9a-f]\{7\}\).*/\1 \2/p' "$1" | LC_ALL=C sort; }
lock_commits "$LAZY_LOCK" > "$TMP/lock.before" || true

# ---------- dotfiles: copy this repo's config into place ----------
step "Installing the config files"
if [ -n "$DOTFILES_DIR" ]; then
  SRC="$DOTFILES_DIR"
else
  SRC="$TMP/dotfiles"
  git clone -q --depth 1 "$DOTFILES_REPO" "$SRC" || die "could not download $DOTFILES_REPO"
fi
SRC_VER="$(git -c safe.directory="$SRC" -C "$SRC" rev-parse HEAD 2>/dev/null || echo unknown)"
PRISTINE="$STATE_DIR/installed" # what the last install put in place, to tell your own edits apart
STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$STATE_DIR"
CHANGED=0
drop_link() { mv "$1" "$1.bak.$STAMP"; warn "moved your link $1 aside (${1##*/}.bak.$STAMP)"; }
install_file() {
  local src="$1" dst="$2" pris="$PRISTINE/$3"
  if [ -L "$dst" ]; then drop_link "$dst"
  elif [ -e "$dst" ] && ! cmp -s "$src" "$dst"; then
    if [ ! -f "$pris" ] || ! cmp -s "$pris" "$dst"; then cp -p "$dst" "$dst.bak.$STAMP"; warn "kept your version of $dst as ${dst##*/}.bak.$STAMP"; fi
  fi
  if ! cmp -s "$src" "$dst" 2>/dev/null; then mkdir -p "$(dirname "$dst")"; cp "$src" "$dst"; CHANGED=$((CHANGED + 1)); fi
  mkdir -p "$(dirname "$pris")"; cp "$src" "$pris"
}
install_tree() {
  local src="$1" dst="$2" key="$3" f k keep; shift 3
  [ -d "$src" ] || die "missing $src in the downloaded repo" # before anything in DST is removed
  if [ -L "$dst" ]; then drop_link "$dst"
  elif [ -d "$dst" ] && [ ! -d "$PRISTINE/$key" ]; then
    mv "$dst" "$dst.bak.$STAMP"; warn "moved your $dst to ${dst##*/}.bak.$STAMP"
  fi
  if [ -d "$PRISTINE/$key" ]; then
    while IFS= read -r f; do
      f="${f#./}"
      [ -e "$src/$f" ] && continue
      if cmp -s "$PRISTINE/$key/$f" "$dst/$f"; then rm -f "${dst:?}/${f:?}"; CHANGED=$((CHANGED + 1)); fi
      rm -f "${PRISTINE:?}/${key:?}/${f:?}"
    done < <(cd "$PRISTINE/$key" && find . -type f)
  fi
  while IFS= read -r f; do
    f="${f#./}"; keep=0
    for k in "$@"; do [ "$f" = "$k" ] && keep=1; done
    if [ "$keep" = 1 ] && [ -e "$dst/$f" ]; then continue; fi
    install_file "$src/$f" "$dst/$f" "$key/$f"
  done < <(cd "$src" && find . -type f | LC_ALL=C sort)
}
has find || die "find is missing (package findutils), it is needed to copy the config"
if [ "$INSTALL_NVIM" = 1 ]; then
  install_tree "$SRC/nvim" "$CONFIG_HOME/nvim" nvim lazyvim.json
  [ -f "$CONFIG_HOME/nvim/init.lua" ] || die "could not copy the nvim config to $CONFIG_HOME/nvim"
fi
[ "$INSTALL_TMUX" = 1 ] && install_file "$SRC/tmux/tmux.conf.local" "$HOME/.tmux.conf.local" tmux.conf.local
install_file "$SRC/shell/env.sh" "$STATE_DIR/env.sh" env.sh
[ "$INSTALL_KARABINER" = 1 ] \
  && install_file "$SRC/karabiner/input-source.json" "$KARA_DIR/assets/complex_modifications/input-source.json" karabiner/input-source.json
if [ "$INSTALL_TAILSCALE" = 1 ] && [ "$TSC_MODE" = user ]; then
  install_file "$SRC/tailscale/tailscale-user" "$LOCAL_BIN/tailscale" tailscale-user
  ln -sf tailscale "$LOCAL_BIN/tsproxy"
  TSC_CLI="$LOCAL_BIN/tailscale"
fi
if [ -x "$TSC_APP" ] && { [ ! -e "$LOCAL_BIN/tailscale" ] || tsc_shim; }; then
  install_file "$SRC/tailscale/tailscale-app" "$LOCAL_BIN/tailscale" tailscale-app
fi
rm -f "$NTFY_HOOK" "$PRISTINE/claude-ntfy.js" # left by an older install (ntfy was dropped)
rm -rf "${STATE_DIR:?}/git.new"; cp -R "$SRC/git" "$STATE_DIR/git.new"
rm -rf "${STATE_DIR:?}/git"; mv "$STATE_DIR/git.new" "$STATE_DIR/git"
if [ "$OS" != Darwin ] || [ "$USE_GHOSTTY" = 1 ]; then
  install_file "$SRC/ghostty/config" "$CONFIG_HOME/ghostty/config" ghostty
  for f in "$HOME/Library/Application Support/com.mitchellh.ghostty/config" \
           "$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"; do
    if [ -s "$f" ] && [ ! -L "$f" ]; then
      mv "$f" "$f.bak.$STAMP" && did "Ghostty: moved your old config aside (${f##*/}.bak.$STAMP), ~/.config/ghostty/config is used now"
    fi
  done
fi
ITERM_UPD=0
if [ "$USE_ITERM" = 1 ] && [ "$NEED_ITERM" = 0 ] && [ -f "$ITERM_PROFILES/dotfiles.json" ] \
   && ! cmp -s "$SRC/iterm2/dotfiles.json" "$ITERM_PROFILES/dotfiles.json"; then ITERM_UPD=1; fi
if [ "$DF_CUR" != "${SRC_VER:0:7}" ] || [ "$CHANGED" -gt 0 ]; then
  if [ -n "$DF_CUR" ]; then did "dotfiles $DF_CUR -> ${SRC_VER:0:7} ($CHANGED files changed)"
  else did "dotfiles ${SRC_VER:0:7} (in $DF_WHERE)"; fi
fi
printf '%s\n' "$SRC_VER" > "$STATE_DIR/version"
link() { # link SRC DST: a symlink; an existing file, or a link elsewhere, is set aside first
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if { [ -e "$dst" ] || [ -L "$dst" ]; } && [ "$(readlink "$dst" 2>/dev/null || true)" != "$src" ]; then
    mv "$dst" "$dst.bak.$STAMP"; warn "moved your $dst aside (${dst##*/}.bak.$STAMP)"
  fi
  ln -sfn "$src" "$dst"
}
if [ "$INSTALL_TMUX" = 0 ]; then :
elif [ "$NEED_OMT" = 0 ]; then
  if git -C "$OH_MY_TMUX" pull --ff-only -q; then
    if [ -n "$OMT_UPD" ]; then set -- $OMT_UPD; did "Oh my tmux! $1 -> $2"; fi
  else warn "could not update Oh my tmux!"; fi
else
  if git clone -q https://github.com/gpakosz/.tmux "$OH_MY_TMUX"; then did "Oh my tmux! $(git -C "$OH_MY_TMUX" rev-parse --short HEAD)"
  else failed "Oh my tmux! (git clone https://github.com/gpakosz/.tmux)"; fi
fi
[ "$INSTALL_TMUX" = 1 ] && [ -f "$OH_MY_TMUX/.tmux.conf" ] && link "$OH_MY_TMUX/.tmux.conf" "$HOME/.tmux.conf"
SOURCE_LINE="[ -f \"$STATE_DIR/env.sh\" ] && . \"$STATE_DIR/env.sh\" # dotfiles"
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  case "$rc" in
    */.zshrc) [ -f "$rc" ] || [ "$OS" = Darwin ] || continue ;;
  esac
  grep -qsF "$SOURCE_LINE" "$rc" || printf '\n%s\n' "$SOURCE_LINE" >> "$rc"
done
case "${SHELL:-}" in
  */bash)
    BASH_LOGIN=""
    for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do [ -f "$f" ] && { BASH_LOGIN="$f"; break; }; done
    if [ -z "$BASH_LOGIN" ]; then
      printf '%s\n' '# dotfiles: a login shell (ssh) reads this file, not ~/.bashrc' \
        '[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"' > "$HOME/.bash_profile"
    elif ! grep -qsE '^[^#]*(^|[;&|{[:space:]])(\.|source)[[:space:]]+[^#]*bashrc' "$BASH_LOGIN" \
         && ! grep -qsF "$SOURCE_LINE" "$BASH_LOGIN"; then
      printf '\n%s\n' "$SOURCE_LINE" >> "$BASH_LOGIN"
    fi ;;
esac
# shellcheck source=shell/env.sh
. "$STATE_DIR/env.sh"

# ---------- What runs in parallel (each a function, started as a job below) ----------
unpack_opt() {
  local f z=z
  f="$TMP/$(basename "$1")"
  case "$1" in *.xz) z=J ;; esac
  fetch "$1" "$f"
  rm -rf "$2.new" && mkdir -p "$2.new"
  tar -C "$2.new" --strip-components=1 -x${z}f "$f"
  rm -rf "$2" && mv "$2.new" "$2"
}
job_nvim() {
  # ---------- Neovim ----------
  if [ "$NEED_NVIM" = 1 ]; then
    step "Installing Neovim ${NVIM_LATEST:-latest} ($NVIM_ARCH) in ~/.local/opt/nvim"
    if [ -n "$NVIM_LATEST" ]; then u="download/$NVIM_LATEST"; else u="latest/download"; fi
    unpack_opt "https://github.com/$NVIM_REPO/releases/$u/nvim-linux-${NVIM_ARCH}.tar.gz" "$LOCAL_OPT/nvim"
    ln -sf "$LOCAL_OPT/nvim/bin/nvim" "$LOCAL_BIN/nvim"
    hash -r
    if ! nvim --version >/dev/null 2>&1 && [ "$NVIM_REPO" = neovim/neovim ]; then
      note "the official build does not run here, using the one for older glibc (neovim-releases)"
      unpack_opt "https://github.com/neovim/neovim-releases/releases/latest/download/nvim-linux-${NVIM_ARCH}.tar.gz" "$LOCAL_OPT/nvim"
      hash -r
    fi
    nvim --version >/dev/null 2>&1 || die "nvim failed to run here (see the log); try a newer OS release"
    v="$(nvim --version)"; v="${v%%$'\n'*}"
    if [ -n "$NVIM_CUR" ]; then did "Neovim ${v#NVIM } (was $NVIM_CUR)"; else did "Neovim ${v#NVIM }"; fi
  fi
}
job_node() {
  # ---------- Node.js (needed by pyright, ts_ls, bashls, prettier, ...) ----------
  if [ "$NEED_NODE" = 1 ] && [ -z "$NODE_LATEST" ]; then NODE_LATEST="$(lk_node || true)"; fi
  if [ "$NEED_NODE" = 1 ] && [ -z "$NODE_LATEST" ]; then
    step "Installing Node.js"
    failed "Node.js (could not look up the latest LTS on nodejs.org)"
  elif [ "$NEED_NODE" = 1 ]; then
    step "Installing Node.js $NODE_LATEST ($NODE_ARCH) in ~/.local/opt/node"
    unpack_opt "https://nodejs.org/dist/$NODE_LATEST/node-$NODE_LATEST-linux-$NODE_ARCH.tar.xz" "$LOCAL_OPT/node"
    for b in node npm npx; do ln -sf "$LOCAL_OPT/node/bin/$b" "$LOCAL_BIN/$b"; done
    hash -r
    if node_ok; then did "Node.js $(node -v)${NODE_CUR:+ (was $NODE_CUR)}"; else failed "Node.js"; fi
  fi
}
job_rel() { # job_rel INDEX: one tool of REL_TOOLS, from its GitHub release
  local nm label repo asset dir files ver cur="${REL_CUR[$1]}" d f v x=x86_64 y=x86_64 a="$ARCH"
  IFS='|' read -r nm label repo asset dir files _ _ <<< "${REL_TOOLS[$1]}"
  [ "$ARCH" = arm64 ] && { x=aarch64; y=arm64; }
  ver="${REL_LATEST[$1]}"; [ -n "$ver" ] || ver="$(gh_latest "$repo")" # the lookup may have failed
  step "Installing $label${ver:+ $ver} in ~/.local/bin"
  [ -n "$ver" ] || { failed "$label (could not look up the latest release)"; return 0; }
  for f in asset dir; do v="${!f//@V/${ver#v}}"; v="${v//@X/$x}"; v="${v//@Y/$y}"; printf -v "$f" '%s' "${v//@A/$a}"; done
  d="$TMP/rel-$nm"; rm -rf "$d"; mkdir -p "$d"
  if fetch_once "https://github.com/$repo/releases/download/$ver/$asset" "$d.dl" \
     && case "$asset" in *.tar.gz) tar -C "$d" -xzf "$d.dl" ;; *) chmod +x "$d.dl" && mv "$d.dl" "$d/$files" ;; esac \
     && [ -x "$d/$dir/${files##* }" ]; then
    for f in $files; do [ ! -f "$d/$dir/$f" ] || mv -f "$d/$dir/$f" "$LOCAL_BIN/$f"; done
    did "$label $ver${cur:+ (was $cur)}"
  else failed "$label ($ver)"; fi
}
job_spicetify() { # Spicetify CLI, Marketplace and the Catppuccin theme, then Spotify themed with them
  local v os=linux d sp="$SPICE_OPT/spicetify" a
  if [ "$NEED_SPICE" = 1 ]; then
    v="$SPICE_LATEST"; [ -n "$v" ] || v="$(gh_latest spicetify/cli)"
    step "Installing Spicetify${v:+ $v} in ~/.local/opt/spicetify"
    [ -n "$v" ] || { failed "Spicetify (could not look up the latest release)"; return 0; }
    [ "$OS" = Darwin ] && os=darwin
    d="$TMP/spicetify"; rm -rf "$d" && mkdir -p "$d"
    # the official installer asks GitHub's API for the version, which fails once the API's limit is hit: not used
    fetch "https://github.com/spicetify/cli/releases/download/$v/spicetify-${v#v}-$os-$ARCH.tar.gz" "$d.tgz"
    tar -C "$d" -xzf "$d.tgz" && [ -x "$d/spicetify" ] || { failed "Spicetify $v (the download is not a Spicetify release)"; return 0; }
    rm -rf "$SPICE_OPT" && mv "$d" "$SPICE_OPT"
    # a script, not a link: spicetify finds its Extensions and CustomApps next to the real file
    printf '#!/bin/sh\n# dotfiles: Spicetify in ~/.local/opt/spicetify\nexec "%s" "$@"\n' "$sp" > "$LOCAL_BIN/spicetify"
    chmod +x "$LOCAL_BIN/spicetify"
    did "Spicetify ${v#v}${SPICE_CUR:+ (was $SPICE_CUR)}"
  fi
  [ -x "$sp" ] || return 0
  if [ "$NEED_SPICE_THEME" = 1 ]; then
    step "Getting Catppuccin for Spotify"
    if [ -d "$SPICE_THEME/.git" ]; then
      if git -C "$SPICE_THEME" pull --ff-only -q; then set -- $SPICE_THEME_UPD; did "Catppuccin for Spotify $1 -> $2"
      else warn "could not update Catppuccin for Spotify ($SPICE_THEME)"; fi
    elif git clone -q https://github.com/catppuccin/spicetify "$SPICE_THEME"; then
      did "Catppuccin for Spotify $(git -C "$SPICE_THEME" rev-parse --short HEAD)"
    else failed "Catppuccin for Spotify (git clone https://github.com/catppuccin/spicetify)"; return 0; fi
  fi
  mkdir -p "$SPICE_CFG/Themes" "$SPICE_CFG/CustomApps"
  link "$SPICE_THEME/catppuccin" "$SPICE_CFG/Themes/catppuccin"
  if [ "$NEED_SPICE_MP" = 1 ]; then
    v="$SPICE_MP_LATEST"; [ -n "$v" ] || v="$(gh_latest spicetify/marketplace)"
    step "Installing Spicetify Marketplace${v:+ $v}"
    d="$TMP/marketplace"; rm -rf "$d" && mkdir -p "$d"
    if [ -n "$v" ] && fetch_once "https://github.com/spicetify/marketplace/releases/download/$v/marketplace.zip" "$d.zip" \
       && unzip -q -o "$d.zip" -d "$d" && [ -f "$d/marketplace-dist/index.js" ]; then
      echo "$v" > "$d/marketplace-dist/.dotfiles-version"
      rm -rf "$SPICE_CFG/CustomApps/marketplace" && mv "$d/marketplace-dist" "$SPICE_CFG/CustomApps/marketplace"
      did "Spicetify Marketplace $v${SPICE_MP_CUR:+ (was $SPICE_MP_CUR)}"
    else failed "Spicetify Marketplace${v:+ $v} (download)"; fi
  fi
  if [ "$NEED_SPICY" = 1 ]; then
    step "Installing Spicy Lyrics"
    mkdir -p "$SPICE_CFG/Extensions"
    v="$SPICY_NEW"; [ -n "$v" ] || v="$(fetch_quiet "$SPICY_URL")"
    case "$v" in
      *spicy-lyrics*) printf '%s\n' "$v" > "$SPICE_CFG/Extensions/spicy-lyrics.mjs"; did "Spicy Lyrics (loads its latest release by itself)" ;;
      *) failed "Spicy Lyrics (download $SPICY_URL)" ;;
    esac
  fi
  [ "$NEED_SPICE_APPLY" = 1 ] || return 0
  step "Theming Spotify (spicetify apply)"
  if [ ! -f "$SPOT_PREFS" ]; then
    failed "Spicetify on Spotify (Spotify has not run yet: open it once and sign in, then run this again)"; return 0
  fi
  # check_spicetify_update 0: no "Cannot fetch latest release info" (GitHub's API limit); this installer updates it
  "$sp" -q config spotify_path "$SPOT_DIR" prefs_path "$SPOT_PREFS" check_spicetify_update 0 \
    current_theme catppuccin color_scheme mocha inject_css 1 inject_theme_js 1 replace_colors 1 overwrite_assets 1
  a=(); for v in $SPICE_APPS; do a+=(custom_apps "$v"); done
  for v in $SPICE_EXT; do a+=(extensions "$v"); done
  for v in $SPICE_EXT_DROP; do a+=(extensions "$v-"); done # NAME- takes it out of the list
  for v in $SPICE_APPS_DROP; do a+=(custom_apps "$v-"); done
  "$sp" -q config "${a[@]}" || true # "already in the list" is not an error
  # Spotify as installed (or after it updated itself): back it up first; else apply alone. -n: Spotify is not restarted
  if [ -f "$SPOT_DIR/Apps/xpui.spa" ]; then "$sp" -n backup apply </dev/null || true; else "$sp" -n apply </dev/null || true; fi
  if spot_themed; then
    echo "$SPICE_STAMP" > "$STATE_DIR/spicetify"
    did "Spotify themed: $SPICE_ON"
  else failed "Spicetify on Spotify (spicetify apply, see the log)"; fi
}
job_ssh() { # tssh / trzsz settings and the ~/.ssh/config line for tsshd
  if [ "$SETUP_SSH" = 1 ] && { [ "$OS" = Darwin ] || [ -d "$HOME/Downloads" ]; }; then
    if [ ! -e "$HOME/.trzsz.conf" ]; then # used by `trzsz ssh`
      mkdir -p "$HOME/Downloads"
      printf 'DefaultDownloadPath = %s/Downloads/\n' "$HOME" > "$HOME/.trzsz.conf"
    fi
    if [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/tssh/tssh.conf" ] && [ ! -e "$HOME/.tssh.conf" ]; then
      mkdir -p "$HOME/Downloads"
      printf '%s\n' "# tssh settings (https://github.com/trzsz/trzsz-ssh#custom-configuration)" \
        "# tsz saves here without asking" "DefaultDownloadPath = ~/Downloads" \
        "# read ~/.ssh/config through ssh -G, so Match blocks work too" "UseOpenSSHConfig = yes" \
        > "$HOME/.tssh.conf"
      did "tssh settings (~/.tssh.conf): tsz saves into ~/Downloads"
    fi
  fi
  if [ "$NEED_SSHCFG" = 1 ]; then
    mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
    [ -f "$SSH_CFG" ] || { : > "$SSH_CFG"; chmod 600 "$SSH_CFG"; }
    printf '%s\n' "" "# dotfiles: where tssh finds tsshd on a server (it installs it in ~/.local/bin)." \
      "# Lines starting with #!! are read by tssh only; ssh ignores them." \
      "Host *" "  #!! TsshdPath ~/.local/bin/tsshd" >> "$SSH_CFG"
    did "~/.ssh/config: TsshdPath ~/.local/bin/tsshd (Host * at the end)"
  fi
}
job_pi() { # pi: npm package in ~/.local/opt/pi (needs Node.js 22.19+), no global install
  local v="${PI_LATEST:-latest}" nv d="$PI_DIR"
  step "Installing pi $v in ~/.local/opt/pi"
  nv="$(node -v 2>/dev/null | tr -d v || true)"
  if [ -z "$nv" ] || ver_lt "$nv" 22.19.0; then failed "pi (needs Node.js 22.19 or newer${nv:+, found $nv})"; return 0; fi
  # over the old package: into a new folder, which takes its place once it is complete
  if [ -d "$PI_OLD" ]; then d="$PI_DIR.new"; rm -rf "$d"; fi
  if npm install --silent --no-fund --no-audit --prefix "$d" "@earendil-works/pi-coding-agent@$v" >/dev/null \
     && [ -x "$d/node_modules/.bin/pi" ] && [ -n "$(pi_version "$d/$PI_PKG")" ]; then
    if [ "$d" != "$PI_DIR" ]; then rm -rf "$PI_DIR"; mv "$d" "$PI_DIR"; fi
    ln -sf "$PI_DIR/node_modules/.bin/pi" "$LOCAL_BIN/pi"
    v="$(pi_version)"
    if [ -n "$PI_CUR" ]; then did "pi $v (was $PI_CUR)"; else did "pi $v"; fi
  else
    [ "$d" = "$PI_DIR" ] || rm -rf "$d"
    failed "pi ($v, npm install @earendil-works/pi-coding-agent)"
  fi
}
job_codex() { # Codex: npm package in ~/.local/opt/codex (the program for this machine is an optional dependency of it)
  local v="${CODEX_LATEST:-latest}" got
  step "Installing Codex $v in ~/.local/opt/codex"
  if ! has npm; then failed "Codex (needs Node.js)"; return 0; fi
  # its own npm cache, removed afterwards: in ~/.npm every version would leave its download of over 150 MB
  npm install --silent --no-fund --no-audit --cache "$CODEX_DIR/.cache" --prefix "$CODEX_DIR" "@openai/codex@$v" >/dev/null || true
  rm -rf "$CODEX_DIR/.cache"
  got="$(codex_version)" # npm says nothing when the optional dependency is missing: ask the program
  if [ -n "$got" ] && { [ "$v" = latest ] || [ "$got" = "$v" ]; }; then
    ln -sf "$CODEX_DIR/node_modules/.bin/codex" "$LOCAL_BIN/codex"
    if [ -n "$CODEX_CUR" ]; then did "Codex $got (was $CODEX_CUR)"; else did "Codex $got"; fi
  else
    failed "Codex ($v, npm install @openai/codex)"
  fi
}
job_npm() { # job_npm INDEX: one tool of NPM_ON, in ~/.local/opt/NAME (needs Node.js 22.19+)
  local nm lab v="${NPM_LATEST[$1]:-latest}" cur="${NPM_CUR[$1]}" nv d
  IFS='|' read -r nm lab _ <<< "${NPM_ON[$1]}"; d="$LOCAL_OPT/$nm"
  step "Installing $lab $v in ~/.local/opt/$nm"
  nv="$(node -v 2>/dev/null | tr -d v || true)"
  if [ -z "$nv" ] || ver_lt "$nv" 22.19.0; then failed "$lab (needs Node.js 22.19 or newer${nv:+, found $nv})"; return 0; fi
  # its own npm cache, removed afterwards, as for Codex
  if npm install --silent --no-fund --no-audit --cache "$d/.cache" --prefix "$d" "$nm@$v" >/dev/null \
     && "$d/node_modules/.bin/$nm" --version >/dev/null 2>&1; then
    ln -sf "$d/node_modules/.bin/$nm" "$LOCAL_BIN/$nm"
    did "$lab $(npm_version "$nm")${cur:+ (was $cur)}"
  else failed "$lab ($v, npm install $nm)"; fi
  rm -rf "$d/.cache"
}
job_tailscale() { # userspace mode: Tailscale's static build (tailscale, tailscaled) in ~/.local/share/tailscale/bin
  local v="$TSC_U_LATEST" d="$TMP/tailscale-dl" n
  [ -n "$v" ] || v="$(lk_tailscale || true)"
  step "Installing Tailscale${v:+ $v} (userspace mode)"
  if [ -z "$v" ]; then failed "Tailscale (could not look up the latest release)"; return 0; fi
  n="tailscale_${v}_$ARCH"; rm -rf "$d"; mkdir -p "$d" "$TSC_DATA/bin"
  if fetch_once "https://pkgs.tailscale.com/stable/$n.tgz" "$d.tgz" \
     && tar -C "$d" -xzf "$d.tgz" "$n/tailscale" "$n/tailscaled" \
     && mv -f "$d/$n/tailscale" "$d/$n/tailscaled" "$TSC_DATA/bin/"; then
    if [ -n "$TSC_U_CUR" ]; then did "Tailscale $v (was $TSC_U_CUR), userspace mode"
    else did "Tailscale $v, userspace mode (tsproxy CMD reaches the tailnet)"; fi
    if "$LOCAL_BIN/tailscale" daemon status >/dev/null 2>&1; then "$LOCAL_BIN/tailscale" daemon restart >/dev/null 2>&1 || true; fi
  else
    failed "Tailscale $v (userspace mode)"
  fi
}
job_uv() {
  # ---------- uv and Python (per user) ----------
  uv_installer() {
    local url=https://github.com/astral-sh/uv/releases/latest/download/uv-installer.sh
    [ -n "$UV_LATEST" ] && url="https://github.com/astral-sh/uv/releases/download/$UV_LATEST/uv-installer.sh"
    ( die() { exit 1; }; fetch "$url" "$TMP/uv-installer.sh" ) &&
      env UV_NO_MODIFY_PATH=1 UV_INSTALL_DIR="$LOCAL_BIN" sh "$TMP/uv-installer.sh" --quiet && [ -x "$LOCAL_BIN/uv" ]
  }
  uv_now() { "$LOCAL_BIN/uv" --version 2>/dev/null | awk '{print $2}'; }
  if [ "$NEED_UV" = 1 ] && [ -n "$UV_CUR" ]; then
    step "Updating uv to ${UV_LATEST:-latest}"
    "$LOCAL_BIN/uv" self update -q ${UV_LATEST:+"$UV_LATEST"} || true
    if [ -n "$UV_LATEST" ] && [ "$(uv_now)" != "$UV_LATEST" ]; then
      note "uv self update stayed at $(uv_now); using the $UV_LATEST installer"
      uv_installer || true
    fi
    v="$(uv_now || true)"
    if [ -z "$v" ]; then failed "uv update (uv no longer runs)"
    elif [ "$v" = "$UV_CUR" ]; then failed "uv update: still $v${UV_LATEST:+, wanted $UV_LATEST}"
    else did "uv $v (was $UV_CUR)"; fi
  elif [ "$NEED_UV" = 1 ]; then
    step "Installing uv ${UV_LATEST:-latest} in ~/.local/bin"
    if uv_installer; then did "uv $(uv_now)"; else failed "uv"; fi
  fi
  hash -r
  if [ "$NEED_PY" = 1 ] && has uv; then
    PY_ARG=(); [ -n "$PY_LATEST" ] && PY_ARG=("$PY_LATEST")
    step "Installing Python ${PY_LATEST:-latest} with uv"
    if { uv python install --default ${PY_ARG[@]+"${PY_ARG[@]}"} >"$TMP/uv-python.log" 2>&1 \
         || { [ ${#PY_ARG[@]} -gt 0 ] && grep -qs 'No download found' "$TMP/uv-python.log" \
              && uv python install --default >>"$TMP/uv-python.log" 2>&1; }; } && [ -x "$LOCAL_BIN/python3" ]; then
      hash -r; v="$("$LOCAL_BIN/python3" --version | awk '{print $2}')"
      if [ -n "$PY_CUR" ]; then did "Python $v (was $PY_CUR)"; else did "Python $v"; fi
    else
      cat "$TMP/uv-python.log" >&2
      r="$(sed "s/${ESC}\[[0-9;]*[A-Za-z]//g; /^[[:space:]]*$/d" "$TMP/uv-python.log" | tail -n 1 | cut -c1-140 || true)"
      failed "Python ${PY_LATEST:-latest} (uv${r:+: $r})"
    fi
  elif [ "$NEED_PY" = 1 ]; then
    failed "Python (needs uv)"
  fi
}
unpack_app() { # unpack_app URL FILE DIR: the .app from a .dmg (Ghostty) or .zip (iTerm2) download, into DIR
  case "$1" in
    *.dmg)
      local mnt="$3.mnt" ok=1
      mkdir -p "$mnt"
      hdiutil attach -nobrowse -readonly -quiet -mountpoint "$mnt" "$2" || return 1
      ditto "$mnt"/*.app "$3/$(basename "$mnt"/*.app)" || ok=0
      hdiutil detach -quiet "$mnt" || true
      [ "$ok" = 1 ] ;;
    *) ditto -x -k "$2" "$3" ;;
  esac
}
job_terminal() {
  # ---------- Terminal: Nerd Font, Ghostty, iTerm2 ----------
  if [ "$NEED_FONT" = 1 ] && [ "$PM" = brew ]; then
    step "Installing JetBrainsMono Nerd Font"
    if HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask font-jetbrains-mono-nerd-font >/dev/null 2>&1; then
      did "JetBrainsMono Nerd Font"
    else failed "JetBrainsMono Nerd Font (brew install --cask font-jetbrains-mono-nerd-font)"; fi
  elif [ "$NEED_FONT" = 1 ]; then
    step "Installing JetBrainsMono Nerd Font ${FONT_VER:-latest} in ~/.local/share/fonts"
    if [ -n "$FONT_VER" ]; then u="download/$FONT_VER"; else u="latest/download"; fi
    u="https://github.com/ryanoasis/nerd-fonts/releases/$u/JetBrainsMono.tar.xz"
    mkdir -p "$TMP/font"
    if fetch_once "$u" "$TMP/font.tar.xz" && tar -xJf "$TMP/font.tar.xz" -C "$TMP/font" \
       && ls "$TMP"/font/JetBrainsMonoNerdFont-*.ttf >/dev/null 2>&1; then
      mkdir -p "$FONT_DIR"
      cp "$TMP"/font/JetBrainsMonoNerdFont-*.ttf "$TMP"/font/JetBrainsMonoNerdFontMono-*.ttf "$FONT_DIR"/
      if has fc-cache; then fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true; fi
      did "JetBrainsMono Nerd Font${FONT_VER:+ $FONT_VER} (pick \"JetBrainsMono Nerd Font\" in your terminal's settings)"
    else failed "JetBrainsMono Nerd Font ($u)"; fi
  fi
  if [ "$NEED_GHOSTTY" = 1 ]; then
    step "Installing Ghostty"
    if HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask ghostty >/dev/null 2>&1; then did "Ghostty (config: ~/.config/ghostty/config)"
    else failed "Ghostty (brew install --cask ghostty)"; fi
  fi
  local t name app cur latest url now
  for t in ${TERM_UPD[@]+"${TERM_UPD[@]}"}; do
    IFS='|' read -r name app cur latest url <<< "$t"
    step "Updating $name to $latest"
    rm -rf "$TMP/app-$name"; mkdir -p "$TMP/app-$name"
    if ( die() { exit 1; }; fetch "$url" "$TMP/app-$name.dl" ) && unpack_app "$url" "$TMP/app-$name.dl" "$TMP/app-$name" \
       && [ -d "$TMP/app-$name/${app##*/}" ]; then
      if mv "$app" "$TMP/app-$name.old" && { mv "$TMP/app-$name/${app##*/}" "$app" || { mv "$TMP/app-$name.old" "$app"; false; }; }; then
        now="$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null || true)"
        did "$name $now (was $cur)"
      else failed "$name update (could not replace $app)"; fi
    else failed "$name update ($url)"; fi
  done
  if [ "$NEED_ITERM" = 1 ]; then
    step "Setting up the iTerm2 profile"
    mkdir -p "$ITERM_PROFILES"
    cp "$SRC/iterm2/dotfiles.json" "$ITERM_PROFILES/dotfiles.json"
    defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "$ITERM_GUID"
    defaults write com.googlecode.iterm2 AllowClipboardAccess -bool true
    did "iTerm2 profile 'Dotfiles (Catppuccin Mocha)' (default; restart iTerm2 to use it)"
  elif [ "${ITERM_UPD:-0}" = 1 ]; then
    step "Updating the iTerm2 profile"
    cp "$SRC/iterm2/dotfiles.json" "$ITERM_PROFILES/dotfiles.json" && did "iTerm2 profile 'Dotfiles (Catppuccin Mocha)' updated"
  fi
  if [ "$NEED_ITERM_THEME" = 1 ]; then
    if defaults write com.googlecode.iterm2 TabStyleWithAutomaticOption -int 5; then
      did "iTerm2 theme Minimal (restart iTerm2 to use it)"
    else failed "iTerm2 theme"; fi
  fi
}
job_claude() {
    if [ "$NEED_CLAUDE" = 1 ] && [ -n "$CLAUDE_CUR" ]; then
      step "Updating Claude Code to ${CLAUDE_LATEST:-latest}"
      if with_timeout 600 claude update >/dev/null 2>&1; then did "Claude Code $(claude --version 2>/dev/null | awk '{print $1}') (was $CLAUDE_CUR)"
      else failed "Claude Code update (run: claude update)"; fi
    elif [ "$NEED_CLAUDE" = 1 ]; then
      step "Installing Claude Code ${CLAUDE_LATEST:-latest}"
      fetch https://claude.ai/install.sh "$TMP/claude-install.sh"
      bash "$TMP/claude-install.sh"
      . "$STATE_DIR/env.sh"; hash -r
      if has claude; then did "Claude Code $(claude --version 2>/dev/null | awk '{print $1}')"
      else failed "Claude Code (its installer ran, but claude is not on PATH; see the log)"; fi
    fi
}
headless() { # headless WHAT LOG PATTERN: dotfiles.headless.install(WHAT); the lines matching PATTERN on screen
  with_timeout 1500 env DOTFILES_HEADLESS_INSTALL=1 nvim --headless -c "lua require('dotfiles.headless').install('$1')" \
    -c "cquit 1" </dev/null 2>&1 | tee "$2" | awk "/$3/ { print; fflush() }" # (BusyBox grep has no --line-buffered)
}
job_mason() {
  step "Installing and updating LSP servers and formatters (Mason)"
  if headless mason "$TMP/headless.log" 'mason: |^!!'; then
    [ "$NEED_LAZY" = 1 ] && did "nvim plugins, LSP servers and formatters (latest)"
    sed -n 's/^ *mason: updating \(.*\)/Mason \1/p; s/^ *mason: installing \(.*\)/Mason \1 (new)/p' "$TMP/headless.log" \
      | tr -d '\r' > "$TMP/mason.done"
    if [ "$NEED_LAZY" = 0 ]; then while IFS= read -r l; do did "$l"; done < "$TMP/mason.done"; fi
  else
    failed "some LSP servers or formatters (open nvim and check :Mason)"
    MASON_LOG="${XDG_STATE_HOME:-$HOME/.local/state}/nvim/mason.log"
    if [ -f "$MASON_LOG" ]; then
      note "Mason's own log: $MASON_LOG"
      grep -i 'error\|fail' "$MASON_LOG" | tail -n 5 | cut -c1-300 >&2 || true
    fi
  fi
}
job_parsers() {
  # ---------- tree-sitter CLI (nvim-treesitter uses it to compile parsers) ----------
  if [ "$NEED_TS" = 1 ] && has npm; then
    step "Installing tree-sitter CLI ${TS_LATEST:-latest} in ~/.local/opt/tree-sitter-cli"
    npm install --silent --prefix "$LOCAL_OPT/tree-sitter-cli" "tree-sitter-cli@${TS_LATEST#v}" >/dev/null 2>&1 \
      || npm install --silent --prefix "$LOCAL_OPT/tree-sitter-cli" tree-sitter-cli@latest >/dev/null \
      || true # checked below (ts_works), which reports it
    ln -sf "$LOCAL_OPT/tree-sitter-cli/node_modules/.bin/tree-sitter" "$LOCAL_BIN/tree-sitter"
    hash -r
    if ! ts_works "$LOCAL_BIN/tree-sitter"; then
      step "tree-sitter binary needs newer glibc, building from source with cargo (takes a few minutes)"
      CARGO=""
      if [ -x "$HOME/.cargo/bin/rustup" ]; then
        "$HOME/.cargo/bin/rustup" update stable --no-self-update >/dev/null 2>&1 || true
        CARGO="$HOME/.cargo/bin/cargo"
      elif has cargo; then
        m="$(cargo --version 2>/dev/null | sed -n 's/^cargo 1\.\([0-9]*\).*/\1/p' || true)"
        [ "${m:-0}" -ge 85 ] && CARGO="$(command -v cargo)"
      fi
      if [ -z "$CARGO" ]; then
        if ( die() { exit 1; }; fetch https://sh.rustup.rs "$TMP/rustup.sh" ) \
           && RUSTUP_INIT_SKIP_PATH_CHECK=yes sh "$TMP/rustup.sh" -y --profile minimal --no-modify-path >/dev/null; then
          did "Rust (rustup, in ~/.cargo)"
          CARGO="$HOME/.cargo/bin/cargo"
        else note "could not install Rust with rustup"; fi
      fi
      ts_args=(install --locked --force tree-sitter-cli)
      [ -n "$TS_LATEST" ] && ts_args+=(--version "${TS_LATEST#v}")
      ts_built=0
      if [ -z "$CARGO" ]; then :
      elif "$CARGO" "${ts_args[@]}"; then ts_built=1
      else
        note "build failed, trying again one step at a time (slower)"
        if CARGO_BUILD_JOBS=1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 "$CARGO" "${ts_args[@]}" -j 1; then ts_built=1; fi
      fi
      if [ "$ts_built" = 1 ]; then
        ln -sf "$HOME/.cargo/bin/tree-sitter" "$LOCAL_BIN/tree-sitter"
      else
        ts_npm="$LOCAL_OPT/tree-sitter-cli/node_modules/.bin/tree-sitter"
        if v="$("$ts_npm" --version 2>&1)" && case "$v" in *"weak version"*"tree-sitter "*) true ;; *) false ;; esac; then
          rm -f "$LOCAL_BIN/tree-sitter"
          printf '%s\n' '#!/usr/bin/env bash' \
            '# dotfiles: the prebuilt tree-sitter, without the "weak version GLIBC_2.39" warning' \
            "\"$ts_npm\" \"\$@\" 2> >(grep -v 'weak version .GLIBC_' >&2)" \
            'rc=$?; wait $! 2>/dev/null; exit $rc' > "$LOCAL_BIN/tree-sitter"
          chmod +x "$LOCAL_BIN/tree-sitter"
          note "using the prebuilt tree-sitter (it runs on this glibc; its warning is hidden)"
        fi
      fi
      hash -r
    fi
    if ts_works "$LOCAL_BIN/tree-sitter"; then
      v="v$("$LOCAL_BIN/tree-sitter" --version | awk '{print $2}')"
      if [ -n "$TS_CUR" ]; then did "tree-sitter CLI $v (was $TS_CUR)"; else did "tree-sitter CLI $v"; fi
    else failed "tree-sitter CLI"; fi
  elif [ "$NEED_TS" = 1 ]; then
    failed "tree-sitter CLI (needs Node.js / npm)"
  fi
  hash -r
  if ! has tree-sitter || ! ts_works tree-sitter; then warn "tree-sitter CLI missing or broken, syntax highlighting parsers will not compile"; fi
  MASON_DIR="$DATA_HOME/nvim/mason"
  if [ -e "$MASON_DIR/bin/tree-sitter" ] && ! "$MASON_DIR/bin/tree-sitter" --version >/dev/null 2>&1; then
    step "Removing Mason's tree-sitter-cli (cannot run on this system)"
    rm -rf "$MASON_DIR/packages/tree-sitter-cli" "$MASON_DIR/bin/tree-sitter"
  fi
  step "Compiling treesitter parsers"
  export CFLAGS="${CFLAGS:--O2}"
  headless parsers "$TMP/parsers.log" 'treesitter round|^!!' || failed "some treesitter parsers (open nvim and run :checkhealth nvim-treesitter)"
}
claude_fix_marketplaces() {
    local km="${CLAUDE_CODE_PLUGIN_CACHE_DIR:-}/known_marketplaces.json" mp src plugins p
    [ -n "${CLAUDE_CODE_PLUGIN_CACHE_DIR:-}" ] && [ -f "$km" ] || return 0
    node -e '
      const fs = require("fs"), dir = process.env.CLAUDE_CODE_PLUGIN_CACHE_DIR;
      const km = JSON.parse(fs.readFileSync(dir + "/known_marketplaces.json", "utf8"));
      let ip = {}; try { ip = JSON.parse(fs.readFileSync(dir + "/installed_plugins.json", "utf8")).plugins || {}; } catch {}
      for (const [mp, m] of Object.entries(km)) {
        const loc = String(m.installLocation || ""), src = m.source || {};
        if (loc === "" || loc.startsWith(dir + "/")) continue;
        const from = src.repo || src.url || src.path;
        if (!from) continue;
        const plugins = Object.keys(ip).filter((k) => k.endsWith("@" + mp) && (ip[k] || []).some((e) => e.scope === "user"));
        console.log([mp, from, plugins.join(" ")].join("\t"));
      }' 2>/dev/null > "$TMP/claude-mps" || return 0
    while IFS=$'\t' read -r mp src plugins; do
      [ -n "$mp" ] || continue
      claude plugin marketplace remove "$mp" >&2 2>&1 || true
      if ! claude plugin marketplace add "$src" >&2 2>&1; then
        failed "Claude marketplace $mp (add it again: claude plugin marketplace add $src)"; continue
      fi
      for p in $plugins; do
        if claude plugin install "$p" >&2 2>&1; then did "Claude plugin ${p%@*} (reinstalled, it was ignored)"
        else failed "Claude plugin $p"; fi
      done
    done < "$TMP/claude-mps"
}
claude_cck() { # warnings only: the skills work without it
  local uv="$LOCAL_BIN/uv" v w
  if [ ! -x "$uv" ]; then warn "cck: skipped, uv is not in ~/.local/bin (the uv step failed, see the log)"; return 0; fi
  step "cck: restart idle sessions after a skills update"
  v="$(cck_commit)"
  if cck_tool; then "$uv" tool upgrade cck >&2 2>&1 || warn "cck: uv tool upgrade cck failed (see the log)"
  elif ! "$uv" tool install "$CCK_SRC" >&2 2>&1; then warn "cck: uv tool install $CCK_SRC failed (see the log)"; return 0; fi
  if ! "$LOCAL_BIN/cck" trigger install --plugins-from "$MY_SKILLS_MP" >&2 2>&1; then
    warn "cck: cck trigger install --plugins-from $MY_SKILLS_MP failed (see the log)"; return 0
  fi
  w="$(cck_commit)"
  if [ -z "$v" ]; then did "cck${w:+ $w}: restarts idle Claude Code sessions after a $MY_SKILLS_MP update"
  elif [ "$v" != "$w" ]; then did "cck $w (was $v)"; fi
}
job_cck_remove() {
  step "Removing cck"
  if [ -x "$LOCAL_BIN/cck" ]; then "$LOCAL_BIN/cck" trigger remove >&2 2>&1 || warn "cck: cck trigger remove failed (see the log)"; fi
  if cck_tool; then "$LOCAL_BIN/uv" tool uninstall cck >&2 2>&1 || warn "cck: uv tool uninstall cck failed (see the log)"; fi
  if cck_tool || cck_trigger; then warn "cck: still installed (see the log)"; else did "cck removed (My Claude skills is off)"; fi
}
claude_my_skills() {
    claude plugin marketplace add "$MY_SKILLS_REPO" >&2 2>&1 || true # fails when it was added before
    if ! claude plugin install "all@$MY_SKILLS_MP" >&2 2>&1; then
      claude plugin marketplace update "$MY_SKILLS_MP" >&2 2>&1 || true
      claude plugin install "all@$MY_SKILLS_MP" >&2 2>&1 \
        || { failed "My Claude skills (claude plugin install all@$MY_SKILLS_MP)"; return 0; }
    fi
    local p
    if [ -z "${MY_SKILLS_OFF:-}" ]; then claude plugin enable "all@$MY_SKILLS_MP" >&2 2>&1 || true # fails when it is on
    else
      claude plugin disable "all@$MY_SKILLS_MP" >&2 2>&1 || true
      for p in $(my_skills_names 2>/dev/null); do
        if my_skills_off "$p"; then claude plugin disable "$p@$MY_SKILLS_MP" >&2 2>&1 || true
        else claude plugin install "$p@$MY_SKILLS_MP" >&2 2>&1 || true; claude plugin enable "$p@$MY_SKILLS_MP" >&2 2>&1 || true; fi
      done
    fi
    my_skills_state || warn "My Claude skills: not every plugin is on or off as chosen (claude plugin list shows them)"
    if my_skills_json set >&2 2>&1; then did "My Claude skills: $MY_SKILLS_REPO, auto-update on${MY_SKILLS_OFF:+, off: $MY_SKILLS_OFF}"
    else failed "My Claude skills auto-update (extraKnownMarketplaces.$MY_SKILLS_MP.autoUpdate in ~/.claude/settings.json)"; fi
    my_skills_list >/dev/null && { note "My Claude skills:"; my_skills_notes; } # after the install: on a first one the copy is new
}
claude_setup_plugins() { # the official marketplace and the helpers for installing plugins and skills
    MP=claude-plugins-official
    claude_fix_marketplaces
    claude plugin marketplace add "anthropics/$MP" >&2 2>&1 || true # its output goes to the log
    INSTALLED_PLUGINS="$(claude plugin list 2>/dev/null || true)"
    MP_REFRESHED=" "
    claude_plugin() { # claude_plugin NAME [MARKETPLACE]
      local mp="${2:-$MP}" out
      case "$INSTALLED_PLUGINS" in *"$1@$mp"*) return 0 ;; esac
      if out="$(claude plugin install "$1@$mp" 2>&1)"; then did "Claude plugin $1"; return 0; fi
      case "$MP_REFRESHED" in
        *" $mp "*) ;;
        *) MP_REFRESHED="$MP_REFRESHED$mp "
           claude plugin marketplace update "$mp" >&2 2>&1 || true
           if out="$(claude plugin install "$1@$mp" 2>&1)"; then did "Claude plugin $1"; return 0; fi ;;
      esac
      printf 'claude plugin install %s@%s:\n%s\n' "$1" "$mp" "$out" >&2
      out="$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g; /^[[:space:]]*$/d' | tail -n 1 \
        | sed 's/.*Failed to install plugin "[^"]*": //' | cut -c1-140)"
      failed "Claude plugin $1@$mp${out:+ ($out)}"
    }
    claude_skill() { # claude_skill NAME REPO PATH_IN_REPO
      local dir="$DATA_HOME/claude-skills/${2//\//_}"
      [ -e "$HOME/.claude/skills/$1" ] && return 0
      [ -d "$dir/.git" ] || git clone -q --depth 1 "https://github.com/$2" "$dir" || { failed "Claude skill $1"; return; }
      mkdir -p "$HOME/.claude/skills"
      ln -sfn "$dir/$3" "$HOME/.claude/skills/$1" && did "Claude skill $1"
    }
}
job_claude_plugins() {
  if [ "$NEED_CLAUDE_ATTR" = 1 ] || [ "$NEED_CLAUDE_PUSH" = 1 ] || [ "$NEED_CLAUDE_AUTO" != 0 ] || [ "$NEED_NTFY_HOOK" = 1 ]; then
    mkdir -p "$HOME/.claude"
    if ! has node; then
      failed "Claude settings (needs Node.js)"
    elif CLAUDE_SETTINGS="$CLAUDE_SETTINGS" PUSH="$NEED_CLAUDE_PUSH" NTFY="$NEED_NTFY_HOOK" \
      AUTO="$NEED_CLAUDE_AUTO" AUTO_START="$CLAUDE_AUTO_START" AUTO_ENV="$CLAUDE_AUTO_ENV" node -e '
      const fs = require("fs"), f = process.env.CLAUDE_SETTINGS;
      let s = {};
      if (fs.existsSync(f)) s = JSON.parse(fs.readFileSync(f, "utf8") || "{}");
      // "" hides the commit trailer / PR line; sessionUrl false drops the Claude-Session link.
      // Keys the user already set are kept.
      if (s.attribution === undefined || s.attribution === null) s.attribution = {};
      if (typeof s.attribution === "object") {
        if (s.attribution.commit === undefined) s.attribution.commit = "";
        if (s.attribution.pr === undefined) s.attribution.pr = "";
        if (s.attribution.sessionUrl === undefined) s.attribution.sessionUrl = false;
      }
      if (process.env.PUSH === "1") {
        for (const k of ["agentPushNotifEnabled", "inputNeededNotifEnabled"]) if (s[k] === undefined) s[k] = true;
      }
      // auto mode: one entry is ours, the others stay. "$defaults" keeps the built-in entries.
      const { AUTO, AUTO_START, AUTO_ENV } = process.env;
      if (AUTO !== "0") {
        const old = s.autoMode?.environment || [], ours = (x) => String(x).startsWith(AUTO_START), at = old.findIndex(ours);
        const env = old.filter((x) => !ours(x));
        if (AUTO === "set") {
          if (!old.length) env.push("$defaults");
          env.splice(at < 0 ? env.length : at, 0, AUTO_ENV);
        }
        if (env.some((x) => x !== "$defaults")) s.autoMode = { ...s.autoMode, environment: env };
        else { delete s.autoMode.environment; if (!Object.keys(s.autoMode).length) delete s.autoMode; }
      }
      // ntfy (dropped): remove the hook entries an older install added (other hooks are kept)
      if (process.env.NTFY === "1") {
        s.hooks = s.hooks || {};
        for (const ev of ["Stop", "Notification"]) {
          let groups = (s.hooks[ev] || []).map((g) => ({ ...g, hooks: (g.hooks || []).filter((h) => !String(h.command || "").includes("claude-ntfy.js")) }))
            .filter((g) => g.hooks.length > 0);
          if (groups.length) s.hooks[ev] = groups; else delete s.hooks[ev];
        }
        if (!Object.keys(s.hooks).length) delete s.hooks;
      }
      fs.writeFileSync(f, JSON.stringify(s, null, 2) + "\n");
    '; then
      [ "$NEED_CLAUDE_ATTR" = 1 ] && did "Claude settings: no co-author or session link in commits and PRs"
      [ "$NEED_CLAUDE_PUSH" = 1 ] && did "Claude settings: phone notifications on (they arrive while Remote Control is on: /remote-control)"
      [ "$NEED_CLAUDE_AUTO" = set ] && did "Claude auto mode: trusts every Git repository"
      [ "$NEED_CLAUDE_AUTO" = remove ] && did "Claude auto mode: no longer trusts every Git repository"
      [ "$NEED_NTFY_HOOK" = 1 ] && did "ntfy: hooks removed (the Claude app pushes instead)"
    else
      failed "Claude settings (could not update ~/.claude/settings.json; is it valid JSON?)"
    fi
  fi
  if [ "$NEED_GIT_HOOK" = 1 ]; then
    if gitg config --global core.hooksPath "$GIT_HOOKS"; then did "git commit-msg hook (core.hooksPath $GIT_HOOKS)"
    else failed "git commit-msg hook"; fi
  elif [ "$RM_GIT_HOOK" = 1 ]; then
    if gitg config --global --unset core.hooksPath; then did "git commit-msg hook: removed (core.hooksPath unset)"
    else failed "git commit-msg hook removal (git config --global --unset core.hooksPath)"; fi
  fi
  if has claude; then
    step "Adding Claude Code plugins"
    claude_setup_plugins
    for p in ${CLAUDE_PLUGINS:-}; do
      case "$(plugin_source "$p")" in
        official) claude_plugin "$p" ;;
        knowledge-work)
          claude plugin marketplace add anthropics/knowledge-work-plugins >&2 2>&1 || true
          claude_plugin "$p" knowledge-work-plugins ;;
        skill)
          case "$p" in
            vercel-react-best-practices) claude_skill "$p" vercel-labs/agent-skills skills/react-best-practices ;;
            *) warn "unknown skill: $p" ;;
          esac ;;
      esac
    done
    if [ "$NEED_MY_SKILLS" = 1 ]; then claude_my_skills
    elif [ "$INSTALL_MY_SKILLS" = 1 ] && my_skills_list >/dev/null; then note "My Claude skills:"; my_skills_notes; fi
    if [ "$DO_CCK" = 1 ]; then claude_cck; fi
  elif [ "$INSTALL_MY_SKILLS" = 1 ]; then
    note "My Claude skills: skipped, there is no claude command"
  fi
  if ! has claude && [ "$NEED_CLAUDE" != 1 ]; then # after an install job_claude has reported the failure already
    failed "Claude Code (see https://code.claude.com/docs/en/troubleshoot-install)"
  fi
}

# ---------- Tools, in parallel ----------
[ "$NEED_NVIM" = 1 ] && job nvim "Neovim" job_nvim
[ "$NEED_NODE" = 1 ] && job node "Node.js" job_node
{ [ "$NEED_UV" = 1 ] || [ "$NEED_PY" = 1 ]; } && job uv "uv and Python" job_uv
for i in ${REL_ON[@]+"${REL_ON[@]}"}; do [ "${REL_NEED[i]}" = 0 ] || job "rel_$i" "${REL_TOOLS[$i]%%|*}" job_rel "$i"; done
[ "$NEED_TSC_USER" = 1 ] && job tailscale "Tailscale" job_tailscale
[ $((NEED_SPICE + NEED_SPICE_MP + NEED_SPICE_THEME + NEED_SPICY + NEED_SPICE_APPLY)) -gt 0 ] && job spicetify "Spicetify" job_spicetify
SSH_TODO="$NEED_SSHCFG"
if [ "$SETUP_SSH" = 1 ] && { [ "$OS" = Darwin ] || [ -d "$HOME/Downloads" ]; } \
   && { [ ! -e "$HOME/.trzsz.conf" ] || { [ ! -e "$HOME/.tssh.conf" ] && [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/tssh/tssh.conf" ]; }; }; then
  SSH_TODO=1 # job_ssh's own test: ~/.trzsz.conf or a tssh config still to write
fi
[ "$SSH_TODO" = 1 ] && job ssh "SSH tools" job_ssh
{ [ "$NEED_FONT" = 1 ] || [ "$NEED_GHOSTTY" = 1 ] || [ "$NEED_ITERM" = 1 ] || [ "$ITERM_UPD" = 1 ] || [ "$NEED_ITERM_THEME" = 1 ] \
  || [ "$NEED_TERM_UPD" = 1 ]; } && job terminal "Terminal setup" job_terminal
[ "$INSTALL_CLAUDE" = 1 ] && [ "$NEED_CLAUDE" = 1 ] && job claude "Claude Code" job_claude
jobs_wait
hash -r
if [ "$INSTALL_KARABINER" = 1 ]; then # after uv and Python: it needs python3
  step "Adding the Caps Lock rule to Karabiner-Elements"
  if ! v="$(kara_rule add "$SRC/karabiner/input-source.json")"; then
    failed "Karabiner rule (could not change ~/.config/karabiner/karabiner.json, see the log; or add it in Karabiner's Settings > Complex Modifications)"
  elif [ -n "$v" ]; then did "Karabiner: Caps Lock switches between English and Chinese, held it is Hyper"; KARA_NEW=1; fi
  step "Setting the shortcut for the previous input source to F18"
  if ! v="$(kara_key set)"; then
    failed "Keyboard shortcut (could not set \"Select the previous input source\" to F18)"; KARA_KEY=failed
  elif [ -n "$v" ]; then did "Keyboard shortcut: \"Select the previous input source\" is F18 now"; KARA_KEY=new; fi
fi
if [ "$RM_KARA" = 1 ]; then
  step "Removing the Caps Lock rule from Karabiner-Elements"
  if kara_rule remove "$SRC/karabiner/input-source.json" >/dev/null; then did "Karabiner: Caps Lock rule removed (the app stays)"
  else failed "Karabiner rule removal (could not change ~/.config/karabiner/karabiner.json, see the log; or remove it in Karabiner's Settings > Complex Modifications)"; fi
fi
if [ "$RM_KARA_KEY" = 1 ]; then
  step "Putting the shortcut for the previous input source back"
  if ! v="$(kara_key restore)"; then failed "Keyboard shortcut (could not put \"Select the previous input source\" back)"
  elif [ -n "$v" ]; then did "Keyboard shortcut: \"Select the previous input source\" is what it was before"
  else note "changed since, left as it is"; fi
fi
if [ "$INSTALL_NVIM" = 1 ]; then
  has nvim || die "Neovim is not installed"
  v="$(nvim --version 2>/dev/null | sed -n 1p)"
  [ -n "$v" ] && ! nvim_ok && warn "$v < 0.11, the config needs 0.11+"
  node_ok || warn "Node.js >= 18 not found, JS-based LSPs (pyright, ts_ls...) will fail"
fi
# shellcheck source=shell/env.sh
. "$STATE_DIR/env.sh"; hash -r

# ---------- nvim plugins, LSP servers, treesitter parsers (all headless) ----------
if [ "$INSTALL_NVIM" = 0 ]; then :
else
step "Installing and updating nvim plugins (LazyVim, up to a minute)"
if with_timeout 900 env DOTFILES_HEADLESS_INSTALL=1 nvim --headless "+Lazy! sync" +qa </dev/null > "$TMP/lazy.log" 2>&1; then
  tr -d '\r' < "$TMP/lazy.log" >> "$INSTALL_LOG" || true
  missing="$(with_timeout 60 env DOTFILES_HEADLESS_INSTALL=1 nvim --headless \
    -c 'lua for _, p in ipairs(require("lazy").plugins()) do if not p._.installed then io.stdout:write(p.name .. " ") end end' \
    -c qa </dev/null 2>/dev/null || true)"
  missing="$(echo $missing)"
  if [ -n "$missing" ]; then
    failed "nvim plugins not downloaded: $missing (run :Lazy sync; the log has git's error)"
  fi
  lock_commits "$LAZY_LOCK" > "$TMP/lock.after" || true
  n="$(wc -l < "$TMP/lock.after" | tr -d ' ')"
  : > "$TMP/plugins.done"
  if [ -s "$TMP/lock.before" ]; then
    awk 'NR == FNR {b[$1] = $2; next} !($1 in b) {print "nvim plugin " $1 " new " $2; next}
         b[$1] != $2 {print "nvim plugin " $1 " " b[$1] " -> " $2}' "$TMP/lock.before" "$TMP/lock.after" > "$TMP/plugins.done" || true
  fi
  m="$(grep -c ' -> ' "$TMP/plugins.done" || true)"
  note "$n plugins, ${m:-0} updated"
  while IFS= read -r l; do did "$l"; done < "$TMP/plugins.done"
else
  tr -d '\r' < "$TMP/lazy.log" >> "$INSTALL_LOG" || true
  [ "$UI" = 1 ] || tail -n 20 "$TMP/lazy.log" | tr -d '\r' >&2
  failed "nvim plugins (Lazy sync failed or timed out, run :Lazy sync)"
fi
job mason "LSP servers and formatters" job_mason
job parsers "Treesitter parsers" job_parsers
fi # Neovim
[ "$NEED_PI" = 1 ] && job pi "pi" job_pi # after Node.js (installed in the first round)
[ "$NEED_CODEX" = 1 ] && job codex "Codex" job_codex
for i in ${NPM_ON[@]+"${!NPM_ON[@]}"}; do
  [ "${NPM_NEED[i]}" = 0 ] || { IFS='|' read -r nm lab _ <<< "${NPM_ON[$i]}"; job "npm_$nm" "$lab" job_npm "$i"; }
done
[ "$INSTALL_CLAUDE" = 1 ] && job claude_plugins "Claude Code plugins" job_claude_plugins
[ "$RM_CCK" = 1 ] && job cck "cck" job_cck_remove
jobs_wait
# shellcheck source=shell/env.sh
. "$STATE_DIR/env.sh"; hash -r
if [ "$INSTALL_CLAUDE" = 1 ]; then
  if has claude; then
    step "Adding Claude Code language-server plugins"
    claude_setup_plugins
    for pair in pyright-lsp:pyright-langserver clangd-lsp:clangd typescript-lsp:typescript-language-server \
                rust-analyzer-lsp:rust-analyzer lua-lsp:lua-language-server gopls-lsp:gopls; do
      if has "${pair#*:}"; then claude_plugin "${pair%%:*}"; fi
    done
  fi
fi

# ---------- Sign in once: GitHub CLI, Cloudflare, Claude Code, Codex, pi, Claude's MCP servers ----------
# no desktop here (a server, or over ssh): print the page instead of trying to open a browser
NO_DESKTOP=0
if [ -n "${SSH_CONNECTION:-}" ] || { [ "$OS" = Linux ] && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; }; then NO_DESKTOP=1; fi
sign_in() { # sign_in LABEL QUESTION CMD...: ask, then run CMD on the terminal; false when not asked or not wanted
  local label="$1" q="$2" old; shift 2
  [ "$HAS_TTY" = 1 ] && [ "${ASSUME_YES:-0}" != 1 ] || return 1
  step_end # the line of the previous step is finished before the question
  ask_yn "$TB$label$TN: $q" later || return 1
  printf '%s[?25h' "$ESC" >/dev/tty
  while IFS= read -rsn1 -t 0.3 _ </dev/tty 2>/dev/null; do :; done
  old="$(trap -p INT)"; trap : INT # Ctrl-C ends this sign-in, not the installer
  "$@" </dev/tty >/dev/tty 2>&1 || true
  trap - INT; eval "$old"
  printf '\n' >/dev/tty
}
SIGNIN=() # the ones left, for the next steps
if [ "$INSTALL_GH" = 1 ] && has gh && ! gh auth status >/dev/null 2>&1; then
  b="${GH_BROWSER:-}"; [ "$NO_DESKTOP" = 1 ] && b="${b:-echo Open this page on your own computer and enter the code:}"
  sign_in "GitHub CLI" "sign in to GitHub now?" env GH_BROWSER="$b" GLAMOUR_STYLE="${GLAMOUR_STYLE:-dark}" gh auth login -h github.com || true
  if gh auth status >/dev/null 2>&1; then did "GitHub CLI: signed in"; else SIGNIN+=("Sign in to GitHub: gh auth login"); fi
fi
if [ "$INSTALL_CLOUDFLARED" = 1 ] && has cloudflared; then
  tunnel_in() { [ -s "${TUNNEL_ORIGIN_CERT:-$HOME/.cloudflared/cert.pem}" ]; }
  if ! tunnel_in; then
    sign_in "cloudflared" "sign in to Cloudflare for tunnels now? (needs a domain there)" cloudflared tunnel login || true
    if tunnel_in; then did "cloudflared: signed in"; else SIGNIN+=("Sign in cloudflared: cloudflared tunnel login (needs a domain on Cloudflare)"); fi
  fi
fi
for e in ${NPM_ON[@]+"${NPM_ON[@]}"}; do # each keeps a sign-in of its own
  IFS='|' read -r nm lab _ <<< "$e"; [ -x "$LOCAL_BIN/$nm" ] || continue
  if [ "$nm" = cf ]; then npm_who=(auth whoami); npm_login=(auth login)
  else npm_who=(whoami --json); npm_login=(login); [ "$NO_DESKTOP" = 0 ] || npm_login+=(--device); fi
  npm_in() { timeout_cmd 30 "$LOCAL_BIN/$nm" "${npm_who[@]}" 2>/dev/null | grep -E '"(loggedIn|authenticated)": *true' >/dev/null; }
  if ! npm_in; then
    sign_in "$lab" "sign in to Cloudflare now?" "$LOCAL_BIN/$nm" "${npm_login[@]}" || true
    if npm_in; then did "$lab: signed in"; else SIGNIN+=("Sign in $lab: $nm ${npm_login[*]}"); fi
  fi
done
CLAUDE_IN=0
if [ "$INSTALL_CLAUDE" = 1 ] && has claude; then
  claude_in() { timeout_cmd 30 claude auth status >/dev/null 2>&1; }
  if claude_in; then CLAUDE_IN=1
  else
    sign_in "Claude Code" "sign in with your Claude account now?" claude auth login || true
    if claude_in; then CLAUDE_IN=1; did "Claude Code: signed in"; else SIGNIN+=("Sign in to Claude Code: claude auth login"); fi
  fi
fi
if [ "$INSTALL_CODEX" = 1 ] && [ -x "$LOCAL_BIN/codex" ]; then
  codex_in() { timeout_cmd 30 "$LOCAL_BIN/codex" login status >/dev/null 2>&1; }
  if ! codex_in; then
    codex_login=(login); [ "$NO_DESKTOP" = 1 ] && codex_login+=(--device-auth)
    codex_sign_in() {
      if [ "$NO_DESKTOP" = 1 ]; then # the code is refused until the account allows it
        printf '  Before you sign in:\n'
        printf '  - Turn on device code sign-in, in a browser: https://chatgpt.com/#settings/Security\n'
        printf '  - Work or school account: ask its admin to turn it on\n'
        printf '  - No such setting: ssh -L 1455:localhost:1455 HOST, then codex login\n'
        [ -z "${TMUX:-}" ] || printf '  - Links in tmux: Shift+Cmd+click (Ghostty)\n'
        printf '\n'
      fi
      "$LOCAL_BIN/codex" "${codex_login[@]}"
    }
    sign_in "Codex" "sign in with ChatGPT now?" codex_sign_in || true
    v=""; [ "$NO_DESKTOP" = 1 ] && v=" (turn on device code sign-in first: https://chatgpt.com/#settings/Security)"
    if codex_in; then did "Codex: signed in"; else SIGNIN+=("Sign in to Codex: codex ${codex_login[*]}$v"); fi
  fi
fi
if [ "$INSTALL_PI" = 1 ] && [ -x "$LOCAL_BIN/pi" ]; then
  pi_in() { # an account or key saved by /login, or a key in the environment
    grep -qs '"type"' "${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json" || env | grep -qE '^[A-Z_]+_(API_KEY|OAUTH_TOKEN)=.'
  }
  if ! pi_in; then
    pi_login() { # which account, then its sign-in
      local p a=(); [ "$NO_DESKTOP" = 1 ] && a=(--no-browser)
      printf '  1 ChatGPT plan   2 Claude   3 GitHub Copilot   %sor a provider ID, such as openrouter%s\n' "$TD" "$TN"
      p="$(ask_line "Account:" 1)"
      case "$p" in 1) p=openai-codex ;; 2) p=anthropic ;; 3) p=github-copilot ;; esac
      "$LOCAL_BIN/pi" auth login "$p" ${a[@]+"${a[@]}"}
    }
    sign_in "pi" "sign in to a model provider now?" pi_login || true
    if pi_in; then did "pi: signed in"; else SIGNIN+=("Sign in to pi: pi auth login openai-codex (ChatGPT; or anthropic, github-copilot, ...), or set an API key such as ANTHROPIC_API_KEY"); fi
  fi
fi
MCP_MUST=(); MCP_OPT=""
if [ "$CLAUDE_IN" = 1 ]; then
  mcp_auth() { # the MCP servers that need a sign-in, one per line
    { cd "$HOME" && timeout_cmd 60 claude mcp list 2>/dev/null || true; } | tr -d '\r' | grep -i 'needs auth' | sed 's/: .*//' || true
  }
  step "Checking which Claude tools need a sign-in"
  v="$(mcp_auth)"
  MCP_OPT="$(printf '%s\n' "$v" | sed -n 's/^plugin:design://p' | tr '\n' ' ')"
  while IFS= read -r l; do case "$l" in ""|plugin:design:*) ;; *) MCP_MUST+=("$l") ;; esac; done <<< "$v"
  if [ ${#MCP_MUST[@]} -gt 0 ]; then
    mcp_login() { # each in turn, any of them can be left out
      local m a=(); [ "$NO_DESKTOP" = 1 ] && a=(--no-browser)
      for m in "${MCP_MUST[@]}"; do
        [ ${#MCP_MUST[@]} -eq 1 ] || ask_yn "$TB$m$TN: sign in?" skipped || continue
        ( cd "$HOME" && claude mcp login ${a[@]+"${a[@]}"} "$m" ) || true
      done
    }
    v="$(printf '%s, ' "${MCP_MUST[@]}")"
    if sign_in "Claude's MCP servers" "sign in now? ${v%, }" mcp_login; then
      step "Checking the sign-ins"
      v="$(mcp_auth)"; left=()
      for m in "${MCP_MUST[@]}"; do
        if printf '%s\n' "$v" | grep -qxF -- "$m"; then left+=("$m"); else did "MCP server $m: signed in"; fi
      done
      MCP_MUST=(${left[@]+"${left[@]}"})
    fi
  fi
fi

# ---------- Tailscale: connect once ----------
TSC_UP_CMD=""
tsc_app_ready() { # open the app and wait until it answers: on its first start macOS asks the user to allow it
  local i ok=1
  open -a Tailscale 2>/dev/null || true
  [ -z "$(tsc_status)" ] || return 0
  [ "$HAS_TTY" = 1 ] && [ "${ASSUME_YES:-0}" != 1 ] || return 1
  step_end
  printf '\n  %sTailscale%s: allow the app and its VPN configuration, as macOS asks\n' "$TB" "$TN" >/dev/tty
  printf '  %sSystem Settings > General > Login Items & Extensions > Network Extensions. Waits up to 3 minutes, any key skips%s\n' "$TD" "$TN" >/dev/tty
  tty_keys
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    if IFS= read -rsn1 -t 2 _ </dev/tty; then break; fi
    if [ -n "$(tsc_status)" ]; then ok=0; break; fi
  done
  tty_back
  return "$ok"
}
if [ "$INSTALL_TAILSCALE" = 1 ] && [ -n "$TSC_CLI" ] && [ "$TSC_NO_SERVICE" = 0 ] \
   && { [ "$TSC_MODE" = system ] || [ -x "$TSC_DATA/bin/tailscaled" ]; }; then
  tsc_ssh=false; [ "$TAILSCALE_SSH" = 1 ] && tsc_ssh=true
  tsc_args=(up --timeout=10m)
  [ "$TSC_GUI" = 1 ] || tsc_args+=(--ssh="$tsc_ssh") # the app cannot serve ssh
  if [ -f "$TSC_CONF" ] && [ "$(tsc_state)" != Stopped ]; then
    # defaults too: tailscaled keeps those of a sign-in that failed, and up refuses to drop one silently
    tsc_args+=(--login-server="${TSC_SERVER:-https://controlplane.tailscale.com}" --hostname="$TSC_NAME")
  else
    [ -n "$TSC_SERVER" ] && tsc_args+=(--login-server="$TSC_SERVER")
    [ -n "$TSC_NAME" ] && tsc_args+=(--hostname="$TSC_NAME")
  fi
  tsc_root=0; [ "$TSC_MODE" = system ] && [ "$TSC_GUI" = 0 ] && [ "$(id -u)" -ne 0 ] && tsc_root=1 # tailscaled runs as root, not as you
  [ "$OS" = Linux ] && [ "$tsc_root" = 1 ] && tsc_args+=(--operator="$(id -un)")
  tsc_sudo=()
  if [ "$tsc_root" = 1 ] && [ "$SUDO_OK" != 0 ] && [ "$BREW_SUDO_OFF" = 0 ]; then # not with NO_SUDO=1
    if [ "$HAS_TTY" = 1 ]; then tsc_sudo=(sudo); else tsc_sudo=(sudo -n); fi
  fi
  tsc() { ${tsc_sudo[@]+"${tsc_sudo[@]}"} "$TSC_CLI" "$@"; }
  tsc_was_up=0; tsc_running && tsc_was_up=1
  if [ "$tsc_was_up" = 0 ] && [ "$TSC_GUI" = 1 ] && { [ -n "${TAILSCALE_AUTHKEY:-}" ] || [ "$TSC_CONNECT" = 1 ]; } && ! tsc_app_ready; then
    TSC_ALLOW=1
  elif [ "$tsc_was_up" = 1 ]; then
    if [ "$TSC_GUI" = 0 ]; then
      step "Tailscale: Tailscale SSH $( [ "$tsc_ssh" = true ] && echo on || echo off )"
      "$TSC_CLI" set --ssh="$tsc_ssh" >/dev/null 2>&1 || on_screen tsc set --ssh="$tsc_ssh" \
        || failed "Tailscale SSH (tailscale set --ssh=$tsc_ssh)"
    fi
    if [ -n "${TAILSCALE_HOSTNAME:-}" ]; then
      step "Tailscale: name $TAILSCALE_HOSTNAME"
      "$TSC_CLI" set --hostname="$TAILSCALE_HOSTNAME" >/dev/null 2>&1 || on_screen tsc set --hostname="$TAILSCALE_HOSTNAME" \
        || failed "Tailscale name (tailscale set --hostname=$TAILSCALE_HOSTNAME)"
    fi
  elif [ -n "${TAILSCALE_AUTHKEY:-}" ]; then
    step "Connecting Tailscale${TSC_SERVER:+ to $TSC_SERVER}"
    ( umask 077; printf '%s\n' "$TAILSCALE_AUTHKEY" > "$TMP/ts-authkey" )
    on_screen tsc "${tsc_args[@]}" --auth-key="file:$TMP/ts-authkey" || true
    rm -f "$TMP/ts-authkey"
  elif [ "$TSC_CONNECT" = 1 ]; then
    step_end
    printf '\n  %sTailscale%s: open the URL below and sign in %s(waits up to 10 minutes)%s\n%s[?25h' "$TB" "$TN" "$D" "$N" "$ESC" >/dev/tty
    tsc "${tsc_args[@]}" </dev/tty >/dev/tty 2>&1 || true
    printf '\n' >/dev/tty
  fi
  if [ "$tsc_was_up" = 0 ]; then
    if tsc_running; then
      v="$("$TSC_CLI" ip -4 2>/dev/null | head -n 1 || true)"
      did "Tailscale: connected${v:+ as $v}${TSC_SERVER:+ (${TSC_SERVER#*://})}"
    else TSC_UP_CMD="${tsc_sudo[*]:+sudo }tailscale ${tsc_args[*]}"; fi # under Next
  fi
fi

# ---------- Next steps (on every run, so nothing is forgotten) ----------
NEXT=()
if [ ${#FAILED[@]} -gt 0 ]; then
  SPACE_END="$(free_mb "$HOME")"
  if grep -qsi 'ENOSPC\|No space left on device' "$INSTALL_LOG" "$TMP"/job.*.log || [ "${SPACE_END:-999}" -lt 200 ]; then
    FAILED+=("(the disk is full: ${SPACE_END:-?} MB free in ~)")
    NEXT+=("Free some space or grow the disk (df -h ~; du -sh ~/.cache ~/.local/share/* | sort -h), then run this again: the items under Not installed failed for lack of space")
  fi
fi
if [ "$INSTALL_NVIM" = 1 ] && [ "$INSTALL_TMUX" = 1 ]; then NEXT+=("Open a new shell, then run nvim or tmux (:checkhealth and :Mason show the details)")
elif [ "$INSTALL_NVIM" = 1 ]; then NEXT+=("Open a new shell, then run nvim (:checkhealth and :Mason show the details)")
elif [ "$INSTALL_TMUX" = 1 ]; then NEXT+=("Open a new shell, then run tmux")
else NEXT+=("Open a new shell (fzf: Ctrl-R, Ctrl-T, Alt-C)"); fi
NEXT+=(${SIGNIN[@]+"${SIGNIN[@]}"})
[ "${TSC_ALLOW:-0}" = 0 ] || NEXT+=("Open the Tailscale app and allow its system extension and VPN configuration, as macOS asks")
[ -n "$TSC_UP_CMD" ] && NEXT+=("Connect Tailscale: $TSC_UP_CMD")
if [ "$INSTALL_TAILSCALE" = 1 ] && [ "$TSC_MODE" = user ] && [ -x "$TSC_DATA/bin/tailscaled" ]; then
  NEXT+=("Tailscale runs in userspace mode (no sudo): reach the tailnet with tsproxy, e.g. tsproxy ssh HOST, tsproxy curl http://HOST")
fi
if [ "$TSC_GUI" = 1 ] && has tailscaled; then
  NEXT+=("Tailscale is here twice, the app and Homebrew's, and both set routes and DNS. To keep the app: sudo brew services stop tailscale; brew uninstall tailscale")
fi
if [ "$TSC_GUI" = 1 ] && [ "$INSTALL_TAILSCALE" = 1 ] && [ "$TAILSCALE_SSH" = 1 ]; then
  NEXT+=("Tailscale SSH is not on: the macOS app cannot be its server, only Homebrew's tailscale can (docs/tailscale.md)")
fi
if [ "$TSC_NO_SERVICE" = 1 ]; then
  v="sudo tailscaled &, no systemd here"; [ "$PM" = brew ] && v="sudo brew services start tailscale"
  NEXT+=("Tailscale: start tailscaled ($v), then run this installer again to connect")
fi
NEXT+=(${TERM_NEXT[@]+"${TERM_NEXT[@]}"})
if [ "$INSTALL_SPICETIFY" = 1 ] && [ "$NEED_SPICE_APPLY" = 1 ] && spot_themed; then
  v=""; spice_off marketplace || v="; Marketplace is in its sidebar"
  NEXT+=("Spotify: restart it, then Settings > Catppuccin > Accent: Blue (as in tmux)$v")
  NEXT+=("  When Spotify updates itself and loses the theme, run this installer again (or: spicetify backup apply)")
fi
if [ "$KARA_NEW" = 1 ]; then
  NEXT+=("Karabiner-Elements: open it once and allow its driver extension, Input Monitoring and Accessibility in System Settings")
fi
case "$KARA_KEY" in
  new) NEXT+=("If Caps Lock does not get you to Chinese, log out and in once (its shortcut, F18, may only apply then)") ;;
  failed) NEXT+=("Turn on the shortcut \"Select the previous input source\" and set it to F18 (what Caps Lock sends to get to Chinese): System Settings > Keyboard > Keyboard Shortcuts > Input Sources") ;;
esac
[ "${DOCKER_RELOGIN:-0}" = 1 ] && NEXT+=("Docker: log out and back in (or run: newgrp docker), then docker runs without sudo")
[ "${DOCKER_NO_SERVICE:-0}" = 1 ] && NEXT+=("Docker: no systemd here, so the daemon was not started (run: sudo dockerd &)")
[ "${docker_ok:-0}" = 1 ] && [ "$PM" = brew ] && NEXT+=("Docker: open Docker Desktop once (Applications) to finish its setup")
if [ ${#MCP_MUST[@]} -gt 0 ]; then
  v="$(printf '%s, ' "${MCP_MUST[@]}")"
  NEXT+=("Sign in to Claude's MCP servers: claude mcp login NAME, or /mcp in claude: ${v%, }")
  case "$v" in *claude.ai*) NEXT+=("  (claude.ai ... entries are connectors from your claude.ai account: remove the ones you do not use there)") ;; esac
fi
[ -n "$MCP_OPT" ] && NEXT+=("Optional, only if you use them with the design plugin: ${MCP_OPT% } (/mcp in claude, pick one, sign in or Disable)")
step_end

# ---------- Summary ----------
if [ "$UI" = 1 ]; then
  el=$((SECONDS - ${RUN_T0:-0})); el="$((el / 60))m$((el % 60))s"
  sum_rows() { # sum_rows ROW...
    local r np=0 nm=0
    for r in "$@"; do
      case "$r" in
        "nvim plugin "*) np=$((np + 1)) ;;
        "Mason "*) nm=$((nm + 1)) ;;
        *) case "$r" in
             *" (was "*) printf '    %s%s%s %s\n' "$Y" "$S_UP" "$N" "${r/ (was / ${D}(was }$N" >&3 ;;
             *" -> "*) printf '    %s%s%s %s\n' "$Y" "$S_UP" "$N" "${r/ -> / $S_TO }" >&3 ;;
             *) printf '    %s%s%s %s\n' "$G" "$S_NEW" "$N" "$r" >&3 ;;
           esac ;;
      esac
    done
    [ "$np" -gt 0 ] && printf '    %s%s%s nvim plugins: %d changed %s(list in the log)%s\n' "$Y" "$S_UP" "$N" "$np" "$D" "$N" >&3
    [ "$nm" -gt 0 ] && printf '    %s%s%s LSP servers and tools (Mason): %d changed %s(list in the log)%s\n' "$Y" "$S_UP" "$N" "$nm" "$D" "$N" >&3
    return 0
  }
  if [ ${#FAILED[@]} -gt 0 ]; then r="$B$Y$S_WARN Done with problems"; else r="$B$G$S_OK Done"; fi
  printf '\n  %s%s %s(%s)%s\n' "$r" "$N" "$D" "$el" "$N" >&3
  if [ ${#SYS_DONE[@]} -gt 0 ]; then printf '\n  %sSystem%s\n' "$B" "$N" >&3; sum_rows "${SYS_DONE[@]}"; fi
  if [ ${#DONE[@]} -gt 0 ]; then printf '\n  %sYou%s\n' "$B" "$N" >&3; sum_rows "${DONE[@]}"; fi
  if [ ${#SYS_DONE[@]} -eq 0 ] && [ ${#DONE[@]} -eq 0 ]; then printf '  %sNothing new was installed.%s\n' "$D" "$N" >&3; fi
  if [ ${#FAILED[@]} -gt 0 ]; then
    printf '\n  %sNot installed%s\n' "$B$R" "$N" >&3
    for r in "${FAILED[@]}"; do printf '    %s%s%s %s\n' "$R" "$S_BAD" "$N" "$r" >&3; done
  fi
  printf '\n  %sNext%s\n' "$B" "$N" >&3
  i=1; for r in "${NEXT[@]}"; do
    case "$r" in "  "*) printf '       %s%s%s\n' "$D" "${r#  }" "$N" >&3 ;; *) printf '    %d. %s\n' "$i" "$r" >&3; i=$((i + 1)) ;; esac
  done
  printf '\n  %sFull log: %s%s\n\n' "$D" "$INSTALL_LOG" "$N" >&3
fi
if [ ${#SYS_DONE[@]} -gt 0 ] || [ ${#DONE[@]} -gt 0 ]; then
  echo "==> Installed:"
  if [ ${#SYS_DONE[@]} -gt 0 ]; then echo "   System, for every user:"; printf '     %s\n' "${SYS_DONE[@]}"; fi
  if [ ${#DONE[@]} -gt 0 ]; then echo "   Only you, in ~:"; printf '     %s\n' "${DONE[@]}"; fi
else
  echo "==> Nothing new was installed"
fi
if [ ${#FAILED[@]} -gt 0 ]; then
  echo "!! Not installed:" >&2
  printf '   %s\n' "${FAILED[@]}" >&2
fi
echo "==> Done. Next steps:"
for r in "${NEXT[@]}"; do case "$r" in "  "*) echo "     ${r#  }" ;; *) echo "   - $r" ;; esac; done
exit 0
}
