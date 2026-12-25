# dotfiles

An installer (`install.sh`) and the config files it copies to a Mac or Linux machine: shell, Neovim, tmux, terminals, coding agents.

## Rules

- **A push to `main` that changes `install.sh` publishes it at once**: `pages.yml` serves it at `seanyeh77.github.io/dotfiles`, which people pipe into bash.
- `install.sh` must run in macOS's own bash 3.2, and `shell/env.sh` in both bash and zsh.
- Everything has to work again on a rerun, without a terminal and without sudo.
- Commit messages are in English and follow Conventional Commits: `<type>(<scope>): <subject>`, imperative, lowercase, at most 72 characters. The reason goes in the body. Scopes: `install`, `nvim`, `tmux`, `shell`, `ghostty`, `iterm2`, `karabiner`, `tailscale`, `git`.
- Docs are in English and say what is true now, not how it came to be; that goes in the commit.

## Checks

| When | Command |
| --- | --- |
| `install.sh` or a script changed | `bash -n FILE` and `shellcheck -S warning FILE`, with no new warnings |
| Neovim config changed | `nvim --headless -c "luafile ci/verify.lua"` |
| tmux or shell config changed | `bash ci/verify-tmux.sh` |
| After a push | `gh run list --limit 2`: installs on every supported system |

The `ci/verify*` scripts check the installed copy, not the checkout: run `DOTFILES_DIR=$PWD bash install.sh` first.

## Where things go

| What | Where |
| --- | --- |
| A new optional item | the checklist and the saved answers in `install.sh`, `README.md`, `docs/options.md` |
| A variable for the user | `docs/options.md` |
| Key bindings | `nvim/lua/config/keymaps.lua`, `tmux/tmux.conf.local`, `docs/editor.md` |
| How an item works | its page in `docs/`, one place only |
