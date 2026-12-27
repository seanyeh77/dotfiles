# shellcheck shell=sh
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) [ -d "$HOME/.local/bin" ] && PATH="$HOME/.local/bin:$PATH" ;;
esac
_d="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/mason/bin"
case ":$PATH:" in
  *":$_d:"*) ;;
  *) [ -d "$_d" ] && PATH="$PATH:$_d" ;;
esac
unset _d
export PATH
case "$-" in *i*)
  case "$(command pwd -P 2>/dev/null)" in
    /*) ;;
    *) case "${PWD:-}" in
         /*) cd -- "$PWD" 2>/dev/null || true ;;
       esac
       case "$(command pwd -P 2>/dev/null)" in
         /*) ;;
         *) printf 'dotfiles: this folder no longer exists, starting in ~\n' >&2
            cd ~ 2>/dev/null || cd / ;;
       esac ;;
  esac ;;
esac
# shellcheck disable=SC3044  # zsh only
if [ -n "${ZSH_VERSION:-}" ] && [ -n "${GHOSTTY_RESOURCES_DIR:-}" ] \
   && [ -f "$GHOSTTY_RESOURCES_DIR/shell-integration/zsh/ghostty-integration" ] \
   && ! typeset -f _ghostty_deferred_init >/dev/null 2>&1; then
  . "$GHOSTTY_RESOURCES_DIR/shell-integration/zsh/ghostty-integration"
fi
dotfiles_ssh() {
  # older tssh refuses a new host (instead of asking) when ~/.ssh/known_hosts does not exist
  [ -e "$HOME/.ssh/known_hosts" ] || (umask 077; mkdir -p "$HOME/.ssh" && : > "$HOME/.ssh/known_hosts") 2>/dev/null
  _t="${TERM:-}"; [ "$_t" = xterm-ghostty ] && _t=xterm-256color
  if [ -t 0 ] && [ -t 1 ] && command -v tssh >/dev/null 2>&1; then TERM="$_t" tssh "$@"
  elif [ -t 0 ] && [ -t 1 ] && command -v trzsz >/dev/null 2>&1; then TERM="$_t" trzsz ssh "$@"
  else TERM="$_t" command ssh "$@"; fi
  _rc=$?
  # A dropped connection leaves on what the remote program (tmux, Claude Code) had set, and the mouse then
  # types "0;72;42M" at the prompt: mouse and focus reports, full screen, key modes and colours off, cursor on
  [ ! -t 1 ] || printf '\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?1004l\033[?1047l\033[=0u\033[>4m\033[0m\033[?25h'
  return "$_rc"
}
if [ -z "${CLAUDE_CODE_PLUGIN_CACHE_DIR:-}" ] && [ -z "${CLAUDE_CONFIG_DIR:-}" ]; then
  _r="$(cd -P "$HOME" >/dev/null 2>&1 && pwd -P)"
  if [ -n "$_r" ] && [ "$_r" != "$HOME" ]; then export CLAUDE_CODE_PLUGIN_CACHE_DIR="$_r/.claude/plugins"; fi
  unset _r
fi
if [ -n "${SSH_CONNECTION:-}" ] && [ -z "${GLAMOUR_STYLE:-}" ]; then export GLAMOUR_STYLE=dark; fi
case "$-" in *i*)
  if [ -z "${SSH_CONNECTION:-}" ] && { command -v tssh >/dev/null 2>&1 || command -v trzsz >/dev/null 2>&1; } \
     && ! grep -qs '^SETUP_SSH=0' "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/answers"; then
    alias ssh=dotfiles_ssh
  fi ;;
esac
_sshk_copy() (
  _key="$1"; shift; _host=""; _n=$#
  while [ "$_n" -gt 0 ]; do
    _a="$1"; shift; _n=$((_n - 1))
    case "$_a" in
      -J) set -- "$@" -o "ProxyJump=$1"; shift; _n=$((_n - 1)) ;;
      -J*) set -- "$@" -o "ProxyJump=${_a#-J}" ;;
      -p|-o|-F) set -- "$@" "$_a" "$1"; shift; _n=$((_n - 1)) ;;
      -p*|-o*|-F*) set -- "$@" "$_a" ;;
      -[bcDEeiIlLmOQRSwW]) shift; _n=$((_n - 1)) ;; # an option with a value ssh-copy-id does not take
      -*) ;;
      *) [ -n "$_host" ] || _host="$_a" ;;
    esac
  done
  [ -n "$_host" ] || { echo "sshk: no host given" >&2; return 1; }
  ssh-copy-id -i "$_key" "$@" "$_host"
)
sshk() {
  _k="$HOME/.ssh/id_ed25519"
  [ -f "$_k.pub" ] || ssh-keygen -q -t ed25519 -N "" -f "$_k" || return
  if ! command ssh -o BatchMode=yes -o ConnectTimeout=5 -o IdentitiesOnly=yes -i "$_k" "$@" true >/dev/null 2>&1; then
    _sshk_copy "$_k.pub" "$@" || return
  fi
  ssh "$@" # the ssh alias above when it is set (tssh / trzsz), else plain OpenSSH
}
# sshf HOST: ssh with your ssh agent forwarded, so git on HOST pushes with your key (nothing is stored there)
sshf() {
  if [ -z "${SSH_AUTH_SOCK:-}" ]; then eval "$(ssh-agent -s)" >/dev/null; fi
  if ! ssh-add -l >/dev/null 2>&1; then
    if [ "$(uname)" = Darwin ]; then ssh-add --apple-use-keychain 2>/dev/null || ssh-add; else ssh-add; fi
  fi
  ssh -A "$@"
}
# On a server reached with a forwarded agent: one fixed socket path (~/.ssh/agent.sock, pointed at the
# latest login's agent) so shells in a tmux started earlier still reach it, and git uses ssh for GitHub
# (https://github.com/ remotes too) while the agent holds a key. DOTFILES_GIT_SSH=0 turns the git part off.
if [ -n "${SSH_CONNECTION:-}" ]; then
  _l="$HOME/.ssh/agent.sock"
  if [ -S "${SSH_AUTH_SOCK:-}" ] && [ "$SSH_AUTH_SOCK" != "$_l" ]; then ln -sf "$SSH_AUTH_SOCK" "$_l" 2>/dev/null; fi
  if [ -S "$_l" ]; then export SSH_AUTH_SOCK="$_l"; fi
  if [ "${DOTFILES_GIT_SSH:-1}" != 0 ] && [ -z "${DOTFILES_GIT_SSH_ON:-}" ] && [ -S "$_l" ] && ssh-add -l >/dev/null 2>&1; then
    _n="${GIT_CONFIG_COUNT:-0}" # added after any git settings already given this way
    export "GIT_CONFIG_KEY_$_n=url.git@github.com:.insteadOf" "GIT_CONFIG_VALUE_$_n=https://github.com/"
    export GIT_CONFIG_COUNT=$((_n + 1)) DOTFILES_GIT_SSH_ON=1
    export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o StrictHostKeyChecking=accept-new}"
  fi
  unset _l _n
fi
case "$-" in *i*)
  if [ "${DOTFILES_FZF:-1}" != 0 ] && command -v fzf >/dev/null 2>&1; then
    _fd=""; if command -v fd >/dev/null 2>&1; then _fd=fd; elif command -v fdfind >/dev/null 2>&1; then _fd=fdfind; fi
    if [ -n "$_fd" ]; then
      : "${FZF_DEFAULT_COMMAND:=$_fd --type f --hidden --follow --exclude .git}"
      : "${FZF_CTRL_T_COMMAND:=$_fd --hidden --follow --exclude .git}"
      : "${FZF_ALT_C_COMMAND:=$_fd --type d --hidden --follow --exclude .git}"
      export FZF_DEFAULT_COMMAND FZF_CTRL_T_COMMAND FZF_ALT_C_COMMAND
    fi
    unset _fd
    : "${FZF_DEFAULT_OPTS:=--height 40% --layout reverse --border \
--color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8,fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc \
--color=marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8,selected-bg:#45475a,border:#6c7086}"
    export FZF_DEFAULT_OPTS
    # shellcheck disable=SC3044,SC1090  # bash / zsh only
    if [ -n "${ZSH_VERSION:-}" ]; then
      typeset -f fzf-history-widget >/dev/null 2>&1 || { _s="$(fzf --zsh 2>/dev/null)" && eval "$_s"; }
    elif [ -n "${BASH_VERSION:-}" ]; then
      declare -F __fzf_history__ >/dev/null 2>&1 || { _s="$(fzf --bash 2>/dev/null)" && eval "$_s"; }
    fi
    unset _s
  fi ;;
esac
case "$-" in *i*)
  _p="/tmp/tailscale-$(id -u)/tailscaled.pid"
  if ! grep -qs tailscaled "/proc/$(cat "$_p" 2>/dev/null)/cmdline" \
     && grep -qs '^# dotfiles: Tailscale in userspace mode' "$HOME/.local/bin/tailscale"; then
    ( "$HOME/.local/bin/tailscale" daemon autostart >/dev/null 2>&1 & )
  fi
  unset _p
  # The macOS app keeps its CLI inside the app: for one installed after dotfiles, until the installer runs again
  if ! command -v tailscale >/dev/null 2>&1 && [ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]; then
    tailscale() { TAILSCALE_BE_CLI=1 /Applications/Tailscale.app/Contents/MacOS/Tailscale "$@"; }
  fi ;;
esac
