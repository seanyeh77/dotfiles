#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
. shell/env.sh
failed=0
check() { if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; failed=$((failed + 1)); fi; }

command -v claude >/dev/null; check "claude on PATH ($(command -v claude || echo none))" $?
claude --version; check "claude --version" $?
list="$(claude plugin list 2>&1)"; echo "$list"

for pair in pyright-lsp:pyright-langserver clangd-lsp:clangd typescript-lsp:typescript-language-server \
            rust-analyzer-lsp:rust-analyzer lua-lsp:lua-language-server gopls-lsp:gopls; do
  if ! command -v "${pair#*:}" >/dev/null; then
    if [ "${pair%%:*}" = gopls-lsp ]; then echo "SKIP gopls-lsp (no go)"; else check "${pair#*:} on PATH" 1; fi
    continue
  fi
  case "$list" in *"${pair%%:*}@claude-plugins-official"*) r=0 ;; *) r=1 ;; esac
  check "plugin ${pair%%:*}" $r
done
# every plugin in install.sh's list (CI installs them all): name|marketplace or skill|description
while IFS='|' read -r n src _; do
  if [ "$src" = skill ]; then r=1; [ -f "$HOME/.claude/skills/$n/SKILL.md" ] && r=0; check "skill $n" "$r"
  else case "$src" in official) m=claude-plugins-official ;; *) m="$src-plugins" ;; esac
    case "$list" in *"$n@$m"*) check "plugin $n@$m" 0 ;; *) check "plugin $n@$m" 1 ;; esac; fi
done < <(sed -n '/^CLAUDE_WORKFLOW_PLUGINS=(/,/^)/s/^  "\([^"|]*|[^"|]*|[^"]*\)"$/\1/p' install.sh)
for n in all teaching-materials-style google-calendar-schedule-entry bash-terminal-progress-ui ui-design-system lean-dev-flow; do
  case "$list" in *"$n@seanyeh77-skills"*) check "skill plugin $n@seanyeh77-skills" 0 ;; *) check "skill plugin $n@seanyeh77-skills" 1 ;; esac
done
node -e 'process.exit(require(process.env.HOME + "/.claude/settings.json").extraKnownMarketplaces?.["seanyeh77-skills"]?.autoUpdate === true ? 0 : 1)'
check "settings: seanyeh77-skills auto-update" $?
systemctl --user show --property=Version >/dev/null 2>&1; check "systemd user manager (for cck)" $?
"$HOME/.local/bin/uv" tool list 2>/dev/null | grep -q '^cck '; check "cck: uv tool" $?
U="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
head -n 1 "$U/cck-restart.path" 2>/dev/null | grep -q '^# Written by cck trigger install'; check "cck: trigger units written by cck" $?
grep -q -- "--plugins-from seanyeh77-skills" "$U/cck-restart.service" 2>/dev/null; check "cck: restarts only for seanyeh77-skills" $?
[ "$(systemctl --user is-active cck-restart.path 2>/dev/null)" = active ]; check "cck: cck-restart.path active" $?
[ "$(systemctl --user is-enabled cck-restart.service 2>/dev/null)" = enabled ]; check "cck: cck-restart.service enabled" $?
read -r attr push ntfy < <(node -e 'const s = require(process.env.HOME + "/.claude/settings.json"), a = s.attribution || {};
  const has = (ev) => (s.hooks?.[ev] || []).some((g) => g.hooks.some((h) => h.command.includes("claude-ntfy.js")));
  console.log([a.commit === "" && a.pr === "" && a.sessionUrl === false, s.agentPushNotifEnabled === true && s.inputNeededNotifEnabled === true,
    !has("Stop") && !has("Notification")].map((ok) => (ok ? 0 : 1)).join(" "))')
check "settings: no co-author attribution" "$attr"; check "settings: phone notifications on" "$push"; check "settings: no ntfy hooks (dropped)" "$ntfy"
[ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/claude-ntfy.js" ]; check "ntfy hook script removed" $?
node -e 'const e = require(process.env.HOME + "/.claude/settings.json").autoMode?.environment || [];
  process.exit(e[0] === "$defaults" && e.filter((x) => x.startsWith("**Source control**: every Git")).length === 1 ? 0 : 1)'
check "settings: auto mode trusts every repository (CLAUDE_AUTO_MODE=1)" $?
t="$(mktemp -d)"
git -C "$t" init -q && git -C "$t" -c user.name=ci -c user.email=ci@example.com commit -q --allow-empty \
  -m "test" -m "Co-Authored-By: Claude <noreply@anthropic.com>
Co-authored-by: Codex <noreply@openai.com>
Co-authored-by: Alice <alice@example.com>
Claude-Session: https://claude.ai/code/x"
msg="$(git -C "$t" log -1 --format=%B)"
case "$msg" in *Claude*|*Codex*) r=1 ;; *Alice*) r=0 ;; *) r=1 ;; esac
check "git hook removes Claude and Codex co-author lines" $r
rm -rf "$t"
echo "========== claude: $failed failed =========="
[ -n "${GITHUB_ACTIONS:-}" ] && echo "::notice title=claude plugins::$(claude --version 2>/dev/null) | $(printf '%s\n' "$list" | grep -o '[a-z0-9-]*@[a-z-]*' | sort -u | tr '\n' ' ')"
exit "$failed"
