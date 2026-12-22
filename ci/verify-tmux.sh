#!/usr/bin/env bash
set -uo pipefail
failed=0
check() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got '$2', want '$3'"; failed=$((failed + 1)); fi; }
TMUX_TMPDIR="$(mktemp -d)"; export TMUX_TMPDIR
T=(tmux -L dotfiles-verify)
TERM=xterm-256color "${T[@]}" new-session -d -x 200 -y 50 || { echo "FAIL tmux could not start"; exit 1; }
sleep 2
check "prefix"      "$("${T[@]}" show -gv prefix)"      "C-a"
check "prefix2"     "$("${T[@]}" show -gv prefix2)"     "None"
check "mouse"       "$("${T[@]}" show -gv mouse)"       "on"
check "mode-keys"   "$("${T[@]}" show -gwv mode-keys)"  "vi"
case "$("${T[@]}" show -gv status-style)" in *"bg=#181825"*) s=catppuccin ;; *) s="$("${T[@]}" show -gv status-style)" ;; esac
check "status bar colours" "$s" "catppuccin"
keys="$("${T[@]}" list-keys -T prefix)"
for k in A '|' - _ h j k l; do
  case "$keys" in *"-T prefix $k "*|*"-T prefix \\$k "*) r=bound ;; *) r=unbound ;; esac
  check "prefix + $k" "$r" "bound"
done
# ssh dropped while a full-screen program had the terminal (a fake tssh): the terminal is as before, the exit status kept
F="$(mktemp -d)"
printf '%s\n' '#!/bin/sh' "printf '\\033[?1049h\\033[?1000h\\033[?1003h\\033[?1006h\\033[?25l'" 'exit 255' > "$F/tssh"; chmod +x "$F/tssh"
for sh in "bash --norc" "zsh -f"; do
  command -v "${sh%% *}" >/dev/null 2>&1 || continue
  p="$("${T[@]}" new-window -P -F '#{pane_id}' "$sh -i")"
  "${T[@]}" send-keys -t "$p" ". \"${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/env.sh\"; PATH=\"$F:\$PATH\"; dotfiles_ssh host; echo \$? > \"$F/rc\"" Enter
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$F/rc" ] && break; sleep 1; done; sleep 1
  check "terminal after a dropped ssh (${sh%% *})" "$(cat "$F/rc" 2>/dev/null) $("${T[@]}" display -t "$p" -p '#{mouse_any_flag}#{mouse_sgr_flag}#{alternate_on}#{cursor_flag}')" "255 0001"
  rm -f "$F/rc"
done
rm -rf "$F"
"${T[@]}" kill-server
for c in trz tsz trzsz tssh tsshd; do
  if command -v "$c" >/dev/null 2>&1; then r=found; else r=missing; fi
  check "$c on PATH" "$r" "found"
done
if command -v gh >/dev/null 2>&1 && gh --version >/dev/null 2>&1; then r=found; else r=missing; fi
check "gh on PATH" "$r" "found"
if [ "$(uname)" = Darwin ]; then
  if ip a 2>/dev/null | grep -q 'inet '; then r=works; else r=missing; fi
  check "ip a (iproute2mac)" "$r" "works"
fi

if command -v fzf >/dev/null 2>&1 && fzf --bash >/dev/null 2>&1; then r=found; else r=missing; fi
check "fzf on PATH (0.48+)" "$r" "found"
if bash --norc -i -c '. "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/env.sh"; declare -F __fzf_history__' >/dev/null 2>&1; then r=loaded; else r=missing; fi
check "fzf in bash" "$r" "loaded"
if command -v zsh >/dev/null 2>&1; then
  if zsh -f -i -c '. "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/env.sh"; typeset -f fzf-history-widget' >/dev/null 2>&1; then r=loaded; else r=missing; fi
  check "fzf in zsh" "$r" "loaded"
fi
echo "========== tmux: $failed failed =========="
exit "$failed"
