#!/usr/bin/env bash
dir="${1:-.}"

encode() { local s="$1"; s="${s//'%'/'%25'}"; s="${s//$'\r'/'%0D'}"; s="${s//$'\n'/'%0A'}"; printf '%s' "$s"; }
strip_ansi() { sed -E $'s/\x1b\\[[0-9;]*[A-Za-z]//g'; }

for name in install install-rerun verify verify-tmux verify-claude; do
  f="$dir/$name.log"
  [ -s "$f" ] || continue
  fails="$(strip_ansi < "$f" | grep -a '^FAIL' || true)"
  [ -n "$fails" ] && echo "::error title=$name failed checks::$(encode "$fails")"
  warns="$(strip_ansi < "$f" | grep -aE '^(!!|xx) |E[0-9]+:|[Ee]rror' | grep -av 'nvim-treesitter/install' | tail -20 || true)"
  [ -n "$warns" ] && echo "::warning title=$name warnings::$(encode "$warns")"
  started="$(strip_ansi < "$f" | grep -ao 'install/[a-z_]*\]: Compiling' | sed -E 's#install/([a-z_]*).*#\1#' | sort -u)"
  done_="$(strip_ansi < "$f" | grep -ao 'install/[a-z_]*\]: Language installed' | sed -E 's#install/([a-z_]*).*#\1#' | sort -u)"
  stuck="$(comm -23 <(printf '%s\n' "$started") <(printf '%s\n' "$done_") | tr '\n' ' ')"
  [ -n "${stuck// }" ] && echo "::error title=$name parsers never finished::$stuck"
  echo "::error title=$name tail::$(encode "$(strip_ansi < "$f" | tail -40)")"
done
exit 0
