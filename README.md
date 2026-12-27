# dotfiles

[![test](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml/badge.svg)](https://github.com/seanyeh77/dotfiles/actions/workflows/test.yml)

One command sets up a shell, Neovim ([LazyVim](https://www.lazyvim.org)) and tmux ([Oh my tmux!](https://github.com/gpakosz/.tmux)) in Catppuccin on macOS or Linux, with coding agents and other tools to choose from. Run it again to update.

```bash
curl -fsSL seanyeh77.github.io/dotfiles | bash
```

## What happens

1. **Choose** the parts in a checklist: `↑↓` move, `Space` toggles, `→` / `←` open and close an item with sub-items, `Enter` continues. The choices are remembered.
2. **Plan**: see what will be installed or updated, split into system changes (sudo) and your `~`. One key confirms.
3. **Install**: runs unattended, with the output in `~/.local/state/dotfiles/install.log`. A first install takes about 2 GB in `~`.
4. **Sign in** to GitHub, Cloudflare, Claude Code, Codex, pi and Claude's MCP servers, each only while it is not signed in. `n` leaves one for later, `Ctrl-C` ends the open one.
5. **Summary**: what changed, what failed and why, and the next steps.

Files are copied, so no checkout of this repo stays behind. A config file you edited is kept as `<name>.bak.<time>`.

## What you can install

Always installed: git, ripgrep, fd, fzf, uv, Python and the [shell setup](docs/terminal.md#shell).

| Item | Default | Details |
| --- | --- | --- |
| Neovim | on | [Editor](docs/editor.md#neovim). The slow part: compilers, LSP servers, parsers, lazygit |
| tmux | on | [Editor](docs/editor.md#tmux) |
| Claude Code, My Claude skills | on | [Coding agents](docs/agents.md) |
| pi, Codex | on | [Coding agents](docs/agents.md) |
| Terminal setup, JetBrainsMono Nerd Font | on | [Terminal](docs/terminal.md). Offered only where they apply |
| SSH tools | on | [SSH](docs/terminal.md#ssh) |
| [GitHub CLI](https://cli.github.com) | on | |
| Cloudflare | off | [cloudflared, Wrangler and cf](docs/cloudflare.md), without sudo |
| Docker | off | Needs sudo. Docker Desktop on macOS; Engine and Compose on Linux, with you in the `docker` group |
| Tailscale | off | [Tailscale or Headscale](docs/tailscale.md), also without sudo |
| Karabiner-Elements | off | [Caps Lock for input sources and shortcuts](docs/karabiner.md), macOS only |
| Spicetify | off | [Spotify in Catppuccin](docs/spicetify.md), only where Spotify is installed |

Turning an item off later stops its updates; what is installed stays, except for the changes its page says are undone.

To install without questions, see [Options](docs/options.md).

## Supported systems

macOS, Debian, Ubuntu, Fedora, RHEL, Arch, openSUSE and WSL, on amd64 or arm64.

- **With sudo**, missing OS packages are added and never upgraded. Arch is the exception: it runs a full `pacman -Syu` first.
- **On macOS**, packages come from Homebrew, and an outdated one that the installer uses is upgraded.
- **Without sudo**, that step is skipped and everything else goes into `~`. git, tar and curl or wget must already be there.
- **On an old glibc**, Neovim comes from `neovim/neovim-releases` and the tree-sitter CLI is built with Rust.
