# Neovim and tmux

## Neovim

The leader is `Space`: press it and wait to see every binding.

| Keys | Action |
| --- | --- |
| `Space Space` / `Space /` / `Space e` | Find file / search text / file explorer |
| `Shift-h` / `Shift-l` | Previous / next file |
| `Ctrl-h/j/k/l` | Move between windows |
| `gd` / `gr` / `K` | Definition / references / docs |
| `Space cr` / `Space cf` / `Space cA` | Rename / format / source actions (Ruff "Fix all") |
| `Space cs` | Outline |
| `Space ci` / `Space cI` | Parent / child classes (C++) |
| `Ctrl-/` | Terminal |
| `Space fy` / `Space fY` / `Space fl` | Copy full path / relative path / path:line |
| `Space fo` | Open in the system app (not over SSH) |
| `Space gg` | lazygit |
| `Space gc` | Compare the file with a commit; again to close |
| `Space gl`, then `Enter` | Compare the whole project with a commit: `gm` message, `q` close |

### With Claude Code

Claude sees the open file and selection, and shows its edits as diffs. In a Claude that is already running, use `/ide`.

| Keys | Action |
| --- | --- |
| `Space ac` | Open or close Claude; inside tmux it opens in a pane |
| `Space as` | Send the selection |
| `Space aa` / `Space ad` | Accept / reject its diff |

### Formatting

Saving formats the file: Python with Ruff (its safe fixes first), nginx config with nginxfmt. `Space uF` turns this off for the current file, `Space uf` for all.

### Languages

Python, C/C++, TypeScript, Rust, Go (with Go 1.21+), Bash, Lua, JSON, YAML, TOML, Docker, Markdown and CMake. Add more with `:LazyExtras`.

- **C/C++**: clangd needs `compile_commands.json`, from `cmake -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON` or `bear -- make`.
- **OpenMP**: type `omp` for snippets such as `omp_parallel_for`, `omp_task` and the clause `omp_reduction`. On a `#pragma omp` line only these are offered, and they replace what you typed. Compile with `-fopenmp` for clangd.

## tmux

The prefix is `Ctrl-a`.

| Prefix, then | Action |
| --- | --- |
| `\|` / `-` | Split side by side / one above the other |
| `h/j/k/l` | Move between panes |
| `+` | Maximize the pane |
| `c` | New window |
| `Ctrl-h` / `Ctrl-l` | Previous / next window |
| `[` | Copy mode: `v` selects, `y` copies |
| `A` | Claude Code next to the pane, connected to the nvim in the same folder |

The mouse is on, so hold `Shift` as well to use the terminal's own clicks: `Shift+Cmd+click` opens a link in Ghostty.
