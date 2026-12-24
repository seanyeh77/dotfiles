# dotfiles

[![test](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml/badge.svg)](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml)

Neovim ([LazyVim](https://www.lazyvim.org)) and tmux ([Oh my tmux!](https://github.com/gpakosz/.tmux)) in Catppuccin, iTerm2 / Ghostty setup, and optional [Claude Code](https://code.claude.com/docs/en/overview), pi, [Codex](https://developers.openai.com/codex/cli), Docker, Tailscale, [Spicetify](https://spicetify.app) and, on macOS, [Karabiner-Elements](https://karabiner-elements.pqrs.org).

## Install

```bash
curl -fsSL seanyeh77.github.io/dotfiles | bash
```

1. **Choose** the optional parts in a checklist (`↑↓`, `Space`, `Enter`); items with sub-items, such as Claude Code and its plugins, start closed (`→` opens, `←` closes; a group with something new starts open). The choices are remembered. Every question, sudo's password included, comes before anything is installed; only the sign-ins wait for the end: GitHub, Claude Code, Codex, pi and Claude's MCP servers, each asked only while it is not signed in (`n` leaves it for later, Ctrl-C ends the one that is open).
2. **Plan**: what will be installed or updated, with versions, split into system changes (sudo) and your `~`. One key to confirm.
3. **Install**: independent downloads, LSP servers, parsers and Claude's plugins run in parallel; the output goes to `~/.local/state/dotfiles/install.log`. It stops early when `~` has too little space (a first install takes about 2 GB).
4. **Summary**: what changed, what failed and why, and the next steps.

Run it again to update. Without a terminal it prints plain lines. Nothing of the repo stays behind: files are copied into `~/.config/nvim`, `~/.tmux.conf.local`, `~/.config/ghostty/config` and `~/.config/dotfiles`; a file you edited is kept as `<name>.bak.<time>`.

- **Neovim** and **tmux** (on by default, the first two items): turn them off where you only need a shell, as on a server you visit now and then; Neovim is the slow part (compilers, LazyVim, LSP servers, parsers, lazygit, clangd, ImageMagick). Turned off, what is installed stays as it is and is no longer updated. Always installed: git, ripgrep, fd, fzf, uv and Python, and the shell setup below.
- **System** (sudo): only missing OS packages (git, ripgrep, and with Neovim or tmux their compilers, clangd and tmux, ...), never upgraded; on Arch `pacman -Syu` first. Skipped without sudo.
- **Only you** (`~`): Neovim, Node.js LTS (with Neovim, Claude Code, pi or Codex), tree-sitter, [uv](https://docs.astral.sh/uv/), Python, lazygit, [gh](https://cli.github.com) (sign in offered at the end), [fzf](https://github.com/junegunn/fzf), nvim plugins, LSP servers, Claude Code, pi and Codex, kept at the latest release.
- **Docker** (off by default, needs sudo): Docker Desktop on macOS, Engine + Compose on Linux, and you in the `docker` group.
- **OS**: macOS, Debian, Ubuntu, Fedora, RHEL, Arch, openSUSE and WSL, on amd64 or arm64. Old glibc gets Neovim from `neovim/neovim-releases` and a tree-sitter CLI built with Rust.

## Tailscale

Off by default. The first run asks for the control server: Enter for Tailscale, or your [Headscale](https://headscale.net) URL (kept in `~/.config/dotfiles/tailscale`). At the end it connects when this machine is not connected yet: open the URL it prints (Headscale shows the admin's register command), or set `TAILSCALE_AUTHKEY` to connect without a browser. Before that first connect it also asks the name this machine shows on the tailnet (Enter keeps its host name). **Tailscale SSH** (`--ssh`) is a sub-option. On Linux you become the operator, so `tailscale up / down / status` need no sudo. On macOS with the Tailscale app, a new shell has `tailscale` too (the app keeps it inside `Tailscale.app`). A rerun only switches Tailscale SSH; `tailscale logout` to change servers.

**Without sudo** (Linux) it runs in userspace mode: `tailscaled` as you, from `~/.local/share/tailscale`, restarted by a new shell after a reboot. Others reach this machine; programs here reach the tailnet through `tsproxy CMD` (`tsproxy ssh HOST`, `scp`, `rsync`, `tsproxy curl http://HOST:8080`). `tailscale daemon start | stop | status | log` controls it. Check that the server allows a program that keeps running after you log out.

## Spicetify

Off by default, the last item of the checklist, offered only where Spotify's desktop app is installed (macOS, or a deb, AUR or flatpak Spotify on Linux; the snap cannot be changed). It themes Spotify with [Spicetify](https://spicetify.app): [Catppuccin](https://github.com/catppuccin/spicetify) Mocha like the terminal, [Marketplace](https://github.com/spicetify/marketplace), lyrics-plus, [Spicy Lyrics](https://github.com/Spikerko/spicy-lyrics) (karaoke lyrics, also in a floating window: Spicy Popup Lyrics in the playback bar; it loads its latest release by itself: on each start Spotify runs code from its author's server, as with the Marketplace copy, with no pinned version), and the extensions keyboardShortcut (Vim keys), fullAppDisplay, shuffle+ and trashbin. Each is a sub-item of Spicetify in the checklist: one turned off is taken out of Spotify at the next run. Karaoke (word by word) lyrics are in lyrics-plus: the Karaoke tab, where the source has word timing (Netease, off by default in its settings, covers most Chinese, Japanese and Korean songs). Do not also install Spicy Lyrics from Marketplace: it would load twice.

- The CLI comes from its GitHub release into `~/.local/opt/spicetify` (`spicetify` in `~/.local/bin`), not from the official installer, and its own update check is off: both ask GitHub's API, which fails with `API rate limit exceeded` on a shared IP. A rerun updates the CLI, Marketplace and the theme (`~/.local/share/catppuccin-spicetify`, linked into `~/.config/spicetify/Themes`).
- On Linux, Spotify's folder is given to you (sudo chown), as Spicetify needs; not made group-writable, so other accounts cannot change what Spotify runs.
- Open Spotify once and sign in before the first run. Afterwards restart Spotify and pick the accent in its Settings (Catppuccin > Accent; Blue matches tmux).
- When Spotify updates itself it loses the theme: run the installer again (or `spicetify backup apply`). Turning the item off leaves Spotify as it is (`spicetify restore` undoes it).

## Karabiner-Elements

macOS only, off by default. Installs [Karabiner-Elements](https://karabiner-elements.pqrs.org) (`brew install --cask`, which asks for your password during the install) with one rule for Caps Lock, `karabiner/input-source.json`. **Tapped**, it switches between English and Chinese when you let go: from English it sends F18, the shortcut for the previous input source, whichever Chinese input method that is; from anything else it selects ABC directly. **Held**, it is Hyper (Control + Option + Shift + Command together), for shortcuts such as Hyper + `C` in Raycast. Caps Lock no longer locks capitals.

- After the install, open Karabiner-Elements once and allow its driver extension, Input Monitoring (recent versions may not ask for it) and Accessibility. The installer turns on the shortcut "Select the previous input source" (System Settings > Keyboard > Keyboard Shortcuts > Input Sources) and sets it to F18; if Caps Lock does not get you to Chinese, log out and in once.
- The rule is copied to `~/.config/karabiner/assets/complex_modifications/` and merged into the selected profile of `~/.config/karabiner/karabiner.json`, where a rule with the same description is replaced; your other rules and settings stay. It comes before your other complex modifications, so another one that uses Caps Lock no longer works: remove it. Simple modifications are applied first: remove one that changes Caps Lock, or the rule never sees the key. A `karabiner.json` with comments is left alone: add the rule in Karabiner's Settings > Complex Modifications.
- Turning the item off removes the rule from `karabiner.json` and puts the shortcut back to what it was (unless you changed it since); the app stays (`brew uninstall --cask karabiner-elements`).
- Why not select Chinese directly: because of a macOS problem, which Karabiner's documentation warns about, a Chinese, Japanese or Korean input method selected by a program is sometimes only half active (Zhuyin then shows `y 9 4` instead of ㄗㄞˋ).

## Terminal

- **iTerm2**: a default profile with Catppuccin Mocha, JetBrainsMono Nerd Font, Option as Alt, and the Minimal theme; restart iTerm2.
- **Ghostty**: `ghostty/config`; it also shows images in nvim, over SSH and in tmux. Installed only when you run the installer in it.
- **macOS**: an outdated Ghostty or iTerm2 is updated (unless it is open), and `ip` comes from [iproute2mac](https://github.com/brona/iproute2mac).
- **Font**: JetBrainsMono Nerd Font on macOS and Linux desktops; servers need none.
- **Over SSH**: copying in nvim and tmux reaches your clipboard (OSC 52).

## Claude Code, pi and Codex

- Plugins (all on by default): commit-commands, code-review, feature-dev, security-guidance, code-simplifier, claude-md-management, superpowers, context7, frontend-design, playwright, design, modern-web-guidance, vercel-react-best-practices, and language-server plugins. New ones are offered on the next run.
- **My Claude skills** (on by default, its own item; skipped without Claude Code): every plugin of [seanyeh77/agent-skills](https://github.com/seanyeh77/agent-skills) (its `all` plugin), with auto-update on in `~/.claude/settings.json`; later plugins arrive with the updates. The checklist lists its plugins under it, with their skills, to leave some out: then the `all` plugin is turned off and each plugin on or off by itself, and a plugin added later is offered on the next run (with all of them on, later plugins arrive with the updates). Each run lists what it holds (what each one does is in that repository's README). On Linux with a systemd user manager it also installs [cck](https://github.com/xian208/cck) (`uv tool install`, `uv tool upgrade` on later runs) and runs `cck trigger install --plugins-from seanyeh77-skills`: after an update of these plugins, idle Claude Code sessions that still run the old copy restart and resume their conversation. Elsewhere this part is skipped. Turning the item off runs `cck trigger remove` and `uv tool uninstall cck`; the plugins stay.
- Phone pushes come from the Claude app, in sessions with Remote Control on: Claude Code pushes when it needs you, and the `phone-notifications` plugin of My Claude skills tells Claude to push when the work is really done. The ntfy hooks of older installs are removed.
- Claude and Codex are never added as co-authors: Claude Code is set not to, and a global git `commit-msg` hook removes such lines of both (not in repos with their own `core.hooksPath`). The hook is a sub-item of Claude Code: turned off, the installer unsets `core.hooksPath` if it is its own, and leaves one you set alone.
- At the end the installer offers to sign in to the MCP servers that need it (`claude mcp login NAME`, or `/mcp` in Claude); those of the design plugin are only listed.
- **pi** ([pi.dev](https://pi.dev), on by default): a minimal coding agent for many models, in `~/.local/opt/pi` (its npm package `@earendil-works/pi-coding-agent`, Node.js 22.19+; the old `@mariozechner` one is replaced, your `~/.pi` stays). The installer offers to sign in (`pi auth login openai-codex` for ChatGPT, `anthropic`, `github-copilot`, ...); or set an API key such as `ANTHROPIC_API_KEY`.
- **Codex** ([OpenAI's coding agent](https://developers.openai.com/codex/cli), on by default): its npm package in `~/.local/opt/codex`, over 400 MB, updated by a rerun. The installer offers the ChatGPT sign-in, with a code to enter on another device where there is no browser (`codex login`, `codex login --device-auth`). For the code, first turn on device code sign-in in [ChatGPT's security settings](https://chatgpt.com/#settings/Security). It reads `AGENTS.md`, not `CLAUDE.md`, and the Claude plugins above are not set up for it. Turned off, an installed Codex stays and is no longer updated.

## Options

Set them before `bash`, e.g. `curl -fsSL seanyeh77.github.io/dotfiles | DOTFILES_ASK=1 bash`.

| Variable | Effect |
| --- | --- |
| `DOTFILES_ASK=1` | Show the checklist again |
| `INSTALL_CLAUDE`, `CLAUDE_PLUGINS="a b"`, `INSTALL_PI`, `INSTALL_CODEX`, `INSTALL_DOCKER`, `SETUP_TERMINAL`, `INSTALL_FONT`, `SETUP_SSH`, `INSTALL_GH`, `INSTALL_TAILSCALE`, `TAILSCALE_SSH`, `INSTALL_MY_SKILLS`, `INSTALL_SPICETIFY`, `INSTALL_KARABINER` (macOS), `INSTALL_NVIM`, `INSTALL_TMUX`, `CLAUDE_GIT_HOOK` | Preset the choices (`1` or `0`) |
| `MY_SKILLS_OFF="a b"` | Plugins of My Claude skills to leave off |
| `SPICETIFY_OFF="a b"` | Spicetify add-ons to leave off: `marketplace`, `lyrics-plus`, `spicy-lyrics.mjs`, `keyboardShortcut.js`, `fullAppDisplay.js`, `shuffle+.js`, `trashbin.js` |
| `TAILSCALE_LOGIN_SERVER=URL`, `TAILSCALE_AUTHKEY=KEY`, `TAILSCALE_HOSTNAME=NAME` | Headscale server; connect with a pre-auth key; the name on the tailnet (also renames a connected machine) |
| `ASSUME_YES=1` | Do not ask before installing |
| `DOTFILES_PLAIN=1` | No spinner, all output on screen |
| `DOTFILES_SERIAL=1` / `0` | One step at a time / always parallel (default: serial under 2 GB free memory) |
| `NO_SUDO=1` / `USE_SUDO=1` | Never use sudo / ask for it even outside an admin group |
| `PYTHON_VERSION=3.13` | Pin Python |
| `DOTFILES_TERMINAL=iterm2\|ghostty\|none`, `NO_ITERM=1`, `NO_GHOSTTY=1` | Which terminal to set up |
| `DOTFILES_DIR=PATH` | Install from this checkout |

## Neovim

The leader is `Space`; press it and wait to see every binding.

| Keys | Action |
| --- | --- |
| `Space Space` / `Space /` / `Space e` | Find file / search text / file explorer |
| `Shift-h` / `Shift-l`, `Ctrl-h/j/k/l` | Previous / next file, move between windows |
| `gd` / `gr` / `K` | Definition / references / docs |
| `Space cr` / `Space cf` / `Space cA` | Rename / format / source actions (Ruff "Fix all") |
| `Space cs`, `Space ci` / `Space cI` | Outline; parent / child classes (C++) |
| `Ctrl-/` | Terminal |
| `Space ac` / `Space as` / `Space aa` / `Space ad` | Open Claude / send selection / accept / reject its diff |
| `Space fy` / `Space fY` / `Space fl` / `Space fo` | Copy full path / relative path / path:line; open in the system app |
| `Space gc`, `Space gl` then `Enter` | Compare the file / the whole project with a commit (`gm` message, `q` close) |
| `Space gg` | lazygit |

- Saving formats the file: Python with Ruff (its safe fixes first), nginx config with nginxfmt. `Space uf` turns it off for the buffer.
- Languages: Python, C/C++, TypeScript, Rust, Go (with Go 1.21+), Bash, Lua, JSON, YAML, TOML, Docker, Markdown, CMake; more with `:LazyExtras`.
- C/C++: clangd needs `compile_commands.json` (`cmake -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` or `bear -- make`).
- OpenMP: type `omp` for snippets (`omp_parallel_for`, `omp_task`, clauses such as `omp_schedule`, `omp_reduction`); on a `#pragma omp` line only these are offered and replace what you typed. Compile with `-fopenmp` for clangd.
- With Claude Code, Claude sees the open file and selection and shows its edits as diffs (in a running Claude: `/ide`).

## tmux

The prefix is `Ctrl-a`: `|` / `-` split, `h/j/k/l` move, `+` maximize, `c` / `n` new / next window, `[` copy mode (`v`, `y`), `A` Claude Code next to the pane.

## SSH

With **SSH tools** (on by default) every machine gets [trzsz](https://github.com/trzsz/trzsz-go), [tssh](https://github.com/trzsz/trzsz-ssh) and [tsshd](https://github.com/trzsz/tsshd); on your own computer `ssh` runs `tssh` (`command ssh` is the plain one).

- `tsz FILE...` / `tsz -d DIR` download to your `~/Downloads`, `trz` uploads, also inside tmux.
- `ssh` alone opens a host menu; in tmux, `Space` picks several and `p` opens each in a pane.
- `sshf HOST`: ssh with your ssh agent forwarded. On HOST, git pushes and pulls GitHub with the key on your computer, `https://github.com/` remotes included, and nothing is stored there; it lasts while you are connected, also in a tmux started earlier. Anyone with root on HOST can use the agent while you are connected, so use it on machines you trust (or add the key with `ssh-add -c` to confirm each use). `DOTFILES_GIT_SSH=0` keeps git on https.
- UDP mode, for servers you run (survives sleep and network changes): open UDP 61001-61999 on the server and add `#!! UdpMode yes` to the host in `~/.ssh/config`.

## Shell

`~/.config/dotfiles/env.sh` is loaded from `~/.bashrc`, `~/.zshrc` and the bash login file. It puts `~/.local/bin` and Mason's tools on `PATH` and adds fzf (`Ctrl-R` history, `Ctrl-T` files, `Alt-C` cd, `**<Tab>`) and `sshk host` (ssh, copying your key first so later logins need no password).
