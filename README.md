# dotfiles

[![test](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml/badge.svg)](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml)

Neovim ([LazyVim](https://www.lazyvim.org)) and tmux ([Oh my tmux!](https://github.com/gpakosz/.tmux)) in the Catppuccin theme, terminal setup for iTerm2 and Ghostty, plus optional [Claude Code](https://code.claude.com/docs/en/overview).

## Install

```bash
curl -fsSL seanyeh77.github.io/dotfiles | bash
```

1. **Choose**: a checklist of the optional parts (Claude Code and its plugins, pi, Docker, terminal setup, Nerd Font, SSH tools, GitHub CLI, Tailscale). `↑↓` move, `Space` toggles, `Enter` continues. Your choices are remembered.
2. **Plan**: what will be installed or updated, with versions, split into system changes (sudo) and your own `~`. One key press to confirm.
3. **Install**: one line per step with a spinner; independent downloads (Neovim, Node.js, uv and Python, lazygit, GitHub CLI, SSH tools, fonts, Claude Code) run in parallel, as do the LSP servers (16 at a time), the treesitter parsers and Claude's plugins; on macOS, `brew update` runs while you read the plan. The commands' output goes to `~/.local/state/dotfiles/install.log`. Before anything is downloaded it checks the free space (a first install takes about 2 GB in `~`) and stops with a message when there is too little; if it stops on an error it did not report, it says so and shows the space left, since a full disk or quota is the usual cause.
4. **Summary**: what changed, what failed and why, and the next steps.

Run it again to update. Without a terminal (CI, `> file`) it prints plain lines with all the output instead.

No copy of this repo stays behind: the files are copied into place (`~/.config/nvim`, `~/.tmux.conf.local`, `~/.config/ghostty/config`, and `~/.config/dotfiles` for the shell setup and git hooks), and the download is deleted. On an update, a file you edited is saved as `<name>.bak.<time>` before it is replaced, and files you added are left alone. The `~/dotfiles` folder of older versions is removed (kept if it has changes of yours).

- **System** (sudo, every user): only missing OS packages such as git, tmux, compilers and ripgrep; installed ones are never upgraded (on Arch, where installing on a system that is not up to date is unsupported, `pacman -Syu` upgrades the system first; the plan says so). Without sudo rights this step is skipped.
- **Docker** (optional, off by default): Docker Desktop on macOS, Docker Engine with Compose on Linux, and you are added to the `docker` group so it runs without sudo (log in again first). Only offered when you have sudo; if Docker is already there, only the group is offered.
- **Tailscale** (optional, off by default): installs Tailscale (Tailscale's package repository on Linux, Homebrew's `tailscale` with `tailscaled` as a service on macOS) and connects at the end. The first run asks for the control server: Enter for Tailscale itself, or the URL of your own [Headscale](https://headscale.net) (`--login-server`); it is kept in `~/.config/dotfiles/tailscale`. Connecting prints a URL to open (on Headscale, a page with the command its admin runs to register the machine) and waits up to 10 minutes; with `TAILSCALE_AUTHKEY=...` (a pre-auth key, never saved) it connects without a browser, also without a terminal. **Tailscale SSH** (`--ssh`, a sub-option, off by default) lets machines on the tailnet ssh in as its ACLs allow, without keys (Headscale needs an `ssh` section in its policy). On Linux you become Tailscale's operator, so `tailscale up`, `down` and `status` need no sudo afterwards. When already connected, a rerun only switches Tailscale SSH on or off; to change servers, `tailscale logout` first. With sudo, `tailscaled` runs as root as usual.

  **Without sudo** (Linux, e.g. a lab or cluster server) it runs in userspace mode instead: Tailscale's static build in `~/.local/share/tailscale`, `tailscaled` running as you with no network device, started by `tailscale` itself and again by a new shell after a reboot. Other machines on the tailnet reach this one (ssh, Tailscale SSH, a port you serve), but programs here reach the tailnet only through its proxy: `tsproxy CMD` runs a command through it (`tsproxy ssh HOST`, `tsproxy scp`, `tsproxy rsync`, `tsproxy curl http://HOST:8080`). `tailscale daemon start | stop | status | log` controls it (after `stop` it stays stopped). Each machine keeps its own identity even when the home folder is shared. Check first that the server allows a program that keeps running after you log out.
- **Only you** (`~`, no sudo): Neovim, Node.js LTS, tree-sitter, [uv](https://docs.astral.sh/uv/), Python, lazygit, the [GitHub CLI](https://cli.github.com) (`gh`, in the checklist; at the end the installer offers `gh auth login` if you are not signed in; over ssh `GLAMOUR_STYLE=dark` is set so gh's prompts are not broken by the terminal's late reply to its colour query), [fzf](https://github.com/junegunn/fzf), nvim plugins, LSP servers and Claude Code, kept at the latest release.
- **OS**: macOS, Debian, Ubuntu, Fedora, RHEL, Arch, openSUSE, Alpine, WSL and Termux, on amd64 or arm64.

## Terminal

- **iTerm2** (macOS): a profile with Catppuccin Mocha, JetBrainsMono Nerd Font and Option as Alt, made the default, and the Minimal theme (title bar in the terminal's colour, if you never picked a theme); restart iTerm2.
- **Ghostty**: `ghostty/config` with the same theme. Unlike iTerm2 it shows images inside nvim, also over SSH and in tmux.
- On macOS both are set up when installed; Ghostty is installed only when you run the installer in it.
- **Updates** (macOS): an older Ghostty or iTerm2 is updated to the release its own updater offers. One that is open (e.g. the one running the installer) is left alone, and the summary says to use its menu, *Check for Updates*.
- **`ip`** (macOS): [iproute2mac](https://github.com/brona/iproute2mac) from Homebrew, so `ip a`, `ip route` and `ip neigh` work as on Linux (common subcommands only; it runs `ifconfig`, `route` and `netstat` underneath).
- **Font**: JetBrainsMono Nerd Font is installed on macOS and on a Linux desktop. Servers you ssh into need none: your own terminal draws the text. Elsewhere, pick a [Nerd Font](https://www.nerdfonts.com) in your terminal, or icons show as boxes.
- **Over SSH**: copying in nvim and tmux reaches your local clipboard (OSC 52), and Ghostty presents itself as `xterm-256color`, so servers need no setup. Locally, Ghostty's `sudo` shell integration keeps its terminfo for commands run with sudo (`sudo mtr`, `sudo htop`).

## Claude Code

Pick it and its plugins in the checklist (all on by default).

- Workflow: commit-commands, code-review, feature-dev, security-guidance, code-simplifier, claude-md-management, superpowers, context7
- Frontend: frontend-design, playwright, design, modern-web-guidance (Google Chrome's web platform guidance), vercel-react-best-practices
- A plugin added to this list later is offered, preselected, the next time you run the installer
- Language-server plugins for the languages nvim supports
- Phone notifications are on: the Claude app on your phone gets a push when Claude is done and when it waits for you (a permission or a question). They arrive while the session has Remote Control on (`/remote-control`); turn either off in `/config` (*Push when Claude decides*, *Push when actions required*), later runs keep your choice.
- **ntfy** (on by default in the checklist): Claude pushes to an [ntfy](https://ntfy.sh) topic every time it is done (with its last message) and when it needs you (a permission or a question). Works without Remote Control, from any machine. The first run asks for the server (default `https://ntfy.sh`, or your own), a topic (a random one is suggested: on a public server the topic is the password) and an optional token, and sends a test message (answer `none` for the topic to turn notifications off). They are kept only on that machine, in `~/.config/dotfiles/ntfy`; edit it to change them. Subscribe to the topic in the ntfy app.
- Claude is never added as a co-author: Claude Code is set not to add `Co-Authored-By` or session links, and a global git `commit-msg` hook removes those lines from any commit (each repository's own hooks still run). Not in repositories that set their own `core.hooksPath` (e.g. husky): there git uses only theirs. It is not added at all when your global git config already sets another `core.hooksPath` (the installer warns).
- At the end the installer lists the MCP servers that still need a sign-in (run `/mcp` in Claude).

**pi** (in the checklist, on by default): [pi](https://pi.dev), a minimal terminal coding agent that works with many models (Claude, GPT, Gemini, local ones). Installed from npm (`@mariozechner/pi-coding-agent`, needs Node.js 20.6+) in `~/.local/opt/pi` and linked as `~/.local/bin/pi`, kept at the latest release. Run `pi`, then `/login` to use a subscription (Claude Pro / Max, ChatGPT, GitHub Copilot, ...), or set an API key such as `ANTHROPIC_API_KEY`. Its settings are in `~/.pi/agent`.

## Options

Set them before `bash`, e.g. `curl -fsSL seanyeh77.github.io/dotfiles | DOTFILES_ASK=1 bash`.

| Variable | Effect |
| --- | --- |
| `DOTFILES_ASK=1` | Show the checklist again |
| `INSTALL_CLAUDE`, `CLAUDE_PLUGINS="a b"`, `INSTALL_DOCKER`, `SETUP_TERMINAL`, `INSTALL_FONT`, `SETUP_SSH`, `CLAUDE_NTFY`, `INSTALL_GH` | Preset the choices (`1` or `0`) |
| `INSTALL_PI` | pi (`1` or `0`) |
| `INSTALL_TAILSCALE`, `TAILSCALE_SSH` | Tailscale and Tailscale SSH (`1` or `0`) |
| `TAILSCALE_LOGIN_SERVER=URL` | Headscale server (`tailscale` or empty: Tailscale itself) |
| `TAILSCALE_AUTHKEY=KEY` | Connect with a pre-auth key, no browser (not saved) |
| `NTFY_URL`, `NTFY_TOPIC`, `NTFY_TOKEN` | ntfy settings without being asked (e.g. `NTFY_TOPIC=... CLAUDE_NTFY=1`) |
| `ASSUME_YES=1` | Do not ask before installing |
| `DOTFILES_PLAIN=1` | No spinner: every command's output on screen |
| `DOTFILES_SERIAL=1` / `0` | One step at a time / always in parallel (default: one at a time when under 2 GB of memory is free) |
| `NO_SUDO=1` / `USE_SUDO=1` | Never use sudo / ask for the sudo password even if you are not in an admin group |
| `PYTHON_VERSION=3.13` | Pin Python instead of the latest |
| `DOTFILES_TERMINAL=iterm2\|ghostty\|none` | Set up only that terminal (`ghostty` installs it if missing) |
| `NO_ITERM=1` / `NO_GHOSTTY=1` | Skip one terminal |
| `DOTFILES_DIR=PATH` | Install from this checkout instead of downloading the repo (the checkout is kept) |

## Neovim

The leader key is `Space`. Press it and wait to see every binding.

| Keys | Action |
| --- | --- |
| `Space Space` / `Space /` | Find file / search text |
| `Space e` | File explorer |
| `Shift-h` / `Shift-l` | Previous / next file |
| `Ctrl-h/j/k/l` | Move between windows |
| `gd` / `gr` / `K` | Definition / references / docs |
| `Space cr` / `Space cf` | Rename / format |
| `Space cA` | Source actions, e.g. Ruff "Fix all" in Python (its safe fixes; the unsafe ones are quick fixes under `Space ca`) |
| `Space cs` | Outline: classes and their members (again to close) |
| `Space ci` / `Space cI` | Parent classes / classes that inherit from this one (C++) |
| `Ctrl-/` | Terminal |
| `Space ac` / `Space as` | Open Claude / send the selection to Claude |
| `Space aa` / `Space ad` | Accept / reject Claude's diff |
| `Space fy` / `Space fY` / `Space fl` | Copy the file's full path / relative path / path:line |
| `Space fo` | Open the file in the system's app, e.g. a PDF in Preview (nvim shows only its first page) |
| `Space gc` | Compare the file with a commit you pick (again to close) |
| `Space gl`, then `Enter` | Compare the whole project with that commit: every changed file, your real files on the right (`gd` works there); `gm` shows the commit message, `q` closes |
| `Space gg` | lazygit: stage, commit, push, browse history |
| `:qa` | Quit |

Saving a Python file also applies Ruff's safe fixes (unused imports, outdated syntax), then formats it; `Space uf` turns formatting on save off for the buffer. nginx config files (`nginx.conf`, files under `/etc/nginx/`) are formatted with nginxfmt (4-space indent), also on save.

Supported languages are Python, C/C++, TypeScript, Rust, Go, Bash, Lua, JSON, YAML, TOML, Docker, Markdown and CMake. To add one, run `:LazyExtras`, or add an import line to `nvim/lua/config/lazy.lua`.

With Claude Code installed, Claude sees the file and selection you have open in nvim and shows its edits as diffs there. In a Claude that was already running, type `/ide` and pick Neovim.

For C/C++, clangd needs a `compile_commands.json` in the project root. Generate it with `cmake -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` or `bear -- make`.

OpenMP in C/C++: type `omp` for snippets, e.g. `omp_parallel_for`, `omp_parallel_for_reduction`, `omp_critical`, `omp_task`, `omp_target_data`, `omp_declare_target`, `omp_lock`, and inside a pragma line the clauses `omp_schedule`, `omp_reduction`, `omp_private`, `omp_collapse`, `omp_depend`, `omp_map` (Tab moves to the next field; a field with choices lists them). On a line already started as `#pragma omp`, only these snippets are offered, and picking a directive replaces the typed `#pragma omp` instead of adding a second one. They live in `nvim/snippets/openmp.json`. For clangd to understand the pragmas and `omp.h`, compile with `-fopenmp` (in `compile_commands.json`, or a `compile_flags.txt` holding `-fopenmp`).

## tmux

The prefix is `Ctrl-a`.

| Keys | Action |
| --- | --- |
| `C-a \|` / `C-a -` | Split side by side / top and bottom |
| `C-a h/j/k/l` | Move between panes |
| `C-a +` | Maximize the pane |
| `C-a c` / `C-a n` | New / next window |
| `C-a [` | Copy mode: `v` to select, `y` to copy |
| `C-a A` | Open Claude Code, connected to the nvim in the same folder |

## SSH

With **SSH tools** ticked in the checklist (the default), every machine gets [trzsz](https://github.com/trzsz/trzsz-go) (`trz` / `tsz`), [tssh](https://github.com/trzsz/trzsz-ssh) and [tsshd](https://github.com/trzsz/tsshd). Unticked, nothing is installed and `ssh` stays OpenSSH (tools an earlier run installed are left in `~/.local/bin`). On your own computer, `ssh` runs `tssh`: it reads `~/.ssh/config` like ssh does and adds the features below. Inside an ssh session, and in scripts, `ssh` stays the plain one; `command ssh` is always the plain one.

### Move files

Logged in to a server with `ssh`, also inside tmux:

| Command | Action |
| --- | --- |
| `tsz FILE...` | Download to your computer's `~/Downloads` (set in `~/.tssh.conf`) |
| `tsz -d DIR` | Download a whole folder |
| `trz` | Upload: pick files on your computer, they land in the current folder |

The server needs `trz` / `tsz`: this installer puts them there, or run `tssh --install-trzsz HOST` from your computer.

### Pick a host

`ssh` on its own opens a menu of the hosts in `~/.ssh/config`: type to search, `Enter` to log in. In tmux, `Space` selects several hosts, then `p` logs in to each in its own pane (`w`: windows).

### Keep sessions alive (UDP mode)

For a server you run yourself, the session can survive your laptop sleeping, a Wi-Fi change or a VPN reconnect, like mosh:

1. The server needs `tsshd` (this installer puts it in `~/.local/bin`, or run `tssh --install-tsshd HOST`) and UDP ports 61001-61999 open, e.g. `sudo ufw allow 61001:61999/udp`.
2. Add `#!! UdpMode yes` to that host in `~/.ssh/config` (ssh ignores `#!!` lines):

   ```
   Host myvm
     HostName 10.1.253.116
     User seanyeh77
     #!! UdpMode yes
   ```

3. `ssh myvm` as usual. After a network break it reconnects by itself; `Ctrl-D` while it waits gives up.

Leave it off for servers whose firewall you cannot change (school or competition clusters): there `ssh` works as usual over TCP. The installer adds one `Host *` line at the end of `~/.ssh/config` so tssh finds `tsshd` in `~/.local/bin` on the server.

## Shell

`~/.config/dotfiles/env.sh` (from `shell/env.sh`) is loaded from `~/.bashrc` and `~/.zshrc`, and from the bash login file (`~/.bash_profile`, `~/.bash_login` or `~/.profile`) when that one does not read `~/.bashrc`, as on some school and lab servers; with none of them, a `~/.bash_profile` that reads `~/.bashrc` is created. It puts `~/.local/bin` and Mason's tools on `PATH`, loads Ghostty's shell integration in zsh (when Ghostty did not inject it), and adds:

| Command | Action |
| --- | --- |
| `Ctrl-R` | fzf: search the command history (type a few letters, `Enter` puts the command on the line) |
| `Ctrl-T` | fzf: pick files and insert their paths (`nvim ` then `Ctrl-T`) |
| `Alt-C` | fzf: pick a folder and cd into it (Option-C on macOS; Left Option is Alt in iTerm2 and Ghostty) |
| `**<Tab>` | fzf completion, e.g. `cd **<Tab>`, `ssh **<Tab>`, `kill **<Tab>` |
| `sshk host` | ssh, but first copy your ed25519 key (`~/.ssh/id_ed25519`, created if missing) to the host if needed, so later logins need no password. Takes ssh's arguments in any order, e.g. `sshk user@host -J jump` |

On a home folder reached through a link (NFS homes such as `/u/cs/...` → `/net/...`), env.sh also sets `CLAUDE_CODE_PLUGIN_CACHE_DIR` to the real path of `~/.claude/plugins`: otherwise Claude Code takes its plugin folder for a network drive and ignores most plugins. The installer then adds such marketplaces again and reinstalls their plugins.

Neovim comes from the official release, which needs glibc 2.34 or newer; on older systems (RHEL / Rocky 8, Debian 11) it comes from `neovim/neovim-releases`, the same Neovim built for glibc 2.17 (its tags can be a few days behind).

Go support in nvim (gopls, goimports, gofumpt) is turned on only with Go 1.21 or newer, which fetches the newer Go these tools need by itself; an older system Go (Debian 12: 1.19) is left alone. On systems whose glibc is too old for the prebuilt tree-sitter CLI, it is built with Rust from rustup in `~/.cargo` (the system's Rust is often too old for it); if the build fails (rustc can crash under a shared server's per-user process limit) it is tried again one step at a time, and as a last resort the prebuilt binary is used when it runs anyway (it needs GLIBC 2.39 only weakly), through a small wrapper that hides its warning.
