# shellcheck shell=sh
# Sourced from ~/.bashrc / ~/.zshrc by install.sh. POSIX sh so it works in bash and zsh.
#   ~/.local/bin                    Claude Code's native installer puts `claude` here
#   ~/.local/share/nvim/mason/bin   LSP servers and formatters installed by Mason, so other
#                                   tools (e.g. Claude Code's language-server plugins) reuse them
# ~/.local/bin goes first; Mason's bin goes last, so tools from the OS and install.sh win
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

# A shell started in a folder that has been deleted (typically a new tmux pane split from a pane
# whose folder was removed) cannot tell where it is: prompts show ".", git and other tools fail.
# Go back into the folder if it was recreated, otherwise start in ~. Only interactive shells.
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

# Ghostty shell integration (zsh), loaded by hand in case auto-injection did not happen
# (e.g. ZDOTDIR is changed): it wraps `ssh` so remote hosts see TERM=xterm-256color
# (Ctrl-L, colours). No-op outside Ghostty or when it is already loaded.
# shellcheck disable=SC3044  # zsh only
if [ -n "${ZSH_VERSION:-}" ] && [ -n "${GHOSTTY_RESOURCES_DIR:-}" ] \
   && [ -f "$GHOSTTY_RESOURCES_DIR/shell-integration/zsh/ghostty-integration" ] \
   && ! typeset -f _ghostty_deferred_init >/dev/null 2>&1; then
  . "$GHOSTTY_RESOURCES_DIR/shell-integration/zsh/ghostty-integration"
fi

# ssh on your own computer (not inside an ssh session) runs tssh: an ssh client that reads
# ~/.ssh/config like ssh, with file transfer built in (on the server: `tsz FILE` saves FILE in
# ~/Downloads here, `trz` uploads, also inside tmux), a host menu (`ssh` alone) and, for hosts
# with `#!! UdpMode yes`, sessions that survive sleep and network changes. Ghostty's terminal type
# is replaced by xterm-256color, which every server knows. `command ssh` is the plain one, and so
# is ssh without a terminal (scripts, pipes).
dotfiles_ssh() {
  _t="${TERM:-}"; [ "$_t" = xterm-ghostty ] && _t=xterm-256color
  if [ -t 0 ] && [ -t 1 ] && command -v tssh >/dev/null 2>&1; then TERM="$_t" tssh "$@"
  elif [ -t 0 ] && [ -t 1 ] && command -v trzsz >/dev/null 2>&1; then TERM="$_t" trzsz ssh "$@"
  else TERM="$_t" command ssh "$@"; fi
}
# Claude Code plugins on a home folder reached through a link (e.g. /u/cs/... -> /net/...: NFS
# homes on school and lab servers). Claude Code then judges its own plugin folder to be on a
# network drive and ignores most plugins ("added but ignored", "does not stay inside the
# marketplace directory"). Giving it the folder's real path fixes that; harmless elsewhere.
if [ -z "${CLAUDE_CODE_PLUGIN_CACHE_DIR:-}" ] && [ -z "${CLAUDE_CONFIG_DIR:-}" ]; then
  # >/dev/null: zsh chpwd hooks (e.g. ls after cd) print even in this subshell
  _r="$(cd -P "$HOME" >/dev/null 2>&1 && pwd -P)"
  if [ -n "$_r" ] && [ "$_r" != "$HOME" ]; then export CLAUDE_CODE_PLUGIN_CACHE_DIR="$_r/.claude/plugins"; fi
  unset _r
fi

# gh asks the terminal for its background colour; over ssh the answer can arrive late and break
# its prompts ("could not prompt: unexpected escape sequence from terminal"). A set GLAMOUR_STYLE
# skips the question (dark: Catppuccin Mocha and most terminal themes).
if [ -n "${SSH_CONNECTION:-}" ] && [ -z "${GLAMOUR_STYLE:-}" ]; then export GLAMOUR_STYLE=dark; fi

# Not when "SSH tools" is unticked in the installer's checklist (SETUP_SSH=0 in its saved answers).
# Interactive shells only: scripts never expand aliases, so the checks would only cost time there
case "$-" in *i*)
  if [ -z "${SSH_CONNECTION:-}" ] && { command -v tssh >/dev/null 2>&1 || command -v trzsz >/dev/null 2>&1; } \
     && ! grep -qs '^SETUP_SSH=0' "${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/answers"; then
    alias ssh=dotfiles_ssh
  fi ;;
esac

# sshk HOST: ssh, but first copy your ed25519 key there if the host does not accept it yet (asks
# for the password once), so later logins need no password. Creates ~/.ssh/id_ed25519 if missing
# (an RSA key is not used, even if you have one).
# ssh-copy-id takes only -p, -o and -F, all before the host: turn ssh's arguments into those, in any
# order (e.g. `sshk user@host -J jump` -> `ssh-copy-id -o ProxyJump=jump user@host`). Other options
# are dropped, and so is a remote command after the host. A subshell, so set -- stays local.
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

# fzf shell integration (interactive bash / zsh): Ctrl-R searches the command history, Ctrl-T
# inserts files, Alt-C (Option-C on macOS) changes into a folder; `**<Tab>` completes paths, e.g.
# `nvim **<Tab>`. Needs fzf 0.48 or newer (install.sh installs one: in ~/.local/bin on Linux, from the package
# manager on macOS, Alpine and Termux). Skipped when your
# own setup already loaded it, or with DOTFILES_FZF=0. fd, when present, lists the files (it skips
# .gitignore'd ones and is faster); the colours are Catppuccin Mocha. Your own FZF_* settings win.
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

# Tailscale in userspace mode (a machine without sudo, see tailscale/tailscale-user in the dotfiles
# repo): start tailscaled again after a reboot, once this machine has signed in and unless you ran
# `tailscale daemon stop`. In the background, so the shell does not wait; interactive shells only.
case "$-" in *i*)
  _p="/tmp/tailscale-$(id -u)/tailscaled.pid"
  if ! grep -qs tailscaled "/proc/$(cat "$_p" 2>/dev/null)/cmdline" \
     && grep -qs '^# dotfiles: Tailscale in userspace mode' "$HOME/.local/bin/tailscale"; then
    ( "$HOME/.local/bin/tailscale" daemon autostart >/dev/null 2>&1 & )
  fi
  unset _p ;;
esac
