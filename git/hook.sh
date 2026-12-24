#!/bin/sh
name="$(basename "$0")"
if [ "$name" = commit-msg ] && [ -f "${1:-}" ]; then
  tmp="$1.dotfiles.$$"
  grep -v -i -E '^(Co-Authored-By:[[:space:]]*(Claude|Codex)|Claude-Session:)' "$1" > "$tmp"
  cat "$tmp" > "$1"
  rm -f "$tmp"
fi
dir="$(git rev-parse --git-common-dir 2>/dev/null)" || exit 0
if [ -x "$dir/hooks/$name" ]; then exec "$dir/hooks/$name" "$@"; fi
exit 0
