# Options

Set them before `bash`:

```bash
curl -fsSL seanyeh77.github.io/dotfiles | DOTFILES_ASK=1 bash
```

A variable you set wins over the remembered choice. Without a terminal there is no checklist: with nothing remembered, Claude Code, pi and Codex are then off, so set theirs to `1`.

## What to install

`1` or `0` each; the defaults are in the [README](../README.md#what-you-can-install).

| Variable | Item |
| --- | --- |
| `INSTALL_NVIM`, `INSTALL_TMUX` | Neovim, tmux |
| `INSTALL_CLAUDE`, `INSTALL_MY_SKILLS` | Claude Code, My Claude skills |
| `CLAUDE_GIT_HOOK` | The git hook that removes AI co-author lines |
| `CLAUDE_AUTO_MODE` | [Auto mode](agents.md#claude-code) trusts every Git repository; off by default |
| `INSTALL_PI`, `INSTALL_CODEX` | pi, Codex |
| `SETUP_TERMINAL`, `INSTALL_FONT` | Terminal setup, JetBrainsMono Nerd Font |
| `SETUP_SSH`, `INSTALL_GH` | SSH tools, GitHub CLI |
| `INSTALL_CLOUDFLARE` | Cloudflare: cloudflared, Wrangler, cf |
| `INSTALL_DOCKER` | Docker |
| `INSTALL_TAILSCALE`, `TAILSCALE_SSH` | Tailscale, Tailscale SSH |
| `INSTALL_KARABINER` | Karabiner-Elements (macOS) |
| `INSTALL_SPICETIFY` | Spicetify |

## Details of an item

| Variable | Effect |
| --- | --- |
| `CLAUDE_PLUGINS="a b"` | Only these Claude Code plugins; `none` for none |
| `MY_SKILLS_OFF="a b"` | Plugins of My Claude skills to leave off |
| `CLOUDFLARE_OFF="a b"` | Cloudflare tools to leave off: `cloudflared`, `wrangler`, `cf` |
| `SPICETIFY_OFF="a b"` | Spicetify add-ons to leave off: `marketplace`, `lyrics-plus`, `spicy-lyrics.mjs`, `keyboardShortcut.js`, `fullAppDisplay.js`, `shuffle+.js`, `trashbin.js` |
| `TAILSCALE_LOGIN_SERVER=URL` | Your Headscale server |
| `TAILSCALE_AUTHKEY=KEY` | Connect with a pre-auth key, without a browser |
| `TAILSCALE_HOSTNAME=NAME` | The name on the tailnet; also renames a connected machine |
| `DOTFILES_TERMINAL=iterm2\|ghostty\|none` | Which terminal to set up |
| `NO_ITERM=1`, `NO_GHOSTTY=1` | Leave that terminal alone |
| `PYTHON_VERSION=3.13` | Pin Python |

## How it runs

| Variable | Effect |
| --- | --- |
| `DOTFILES_ASK=1` | Show the checklist again, set to your last choices |
| `ASSUME_YES=1` | Do not ask before installing |
| `NO_SUDO=1` | Never use sudo |
| `USE_SUDO=1` | Ask for sudo even outside an admin group |
| `DOTFILES_PLAIN=1` | No spinner, all output on screen |
| `DOTFILES_SERIAL=1` / `0` | One step at a time / always parallel. By default serial under 2 GB of free memory |
| `DOTFILES_DIR=PATH` | Install from this checkout |

## In your shell

Set these before `~/.config/dotfiles/env.sh` is loaded.

| Variable | Effect |
| --- | --- |
| `DOTFILES_FZF=0` | No fzf key bindings |
| `DOTFILES_GIT_SSH=0` | git stays on https when your ssh agent is forwarded ([sshf](terminal.md#push-to-github-from-a-server)) |
