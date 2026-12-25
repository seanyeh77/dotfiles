# Terminal, SSH and shell

## Terminal

- **iTerm2** gets a default profile with Catppuccin Mocha, JetBrainsMono Nerd Font and Option as Alt, and the Minimal theme. Restart iTerm2 to see it.
- **Ghostty** gets `~/.config/ghostty/config`. It also shows images in nvim, over SSH and in tmux. The app is installed only when you choose it with `DOTFILES_TERMINAL=ghostty` or run the installer in it.
- On macOS an outdated Ghostty or iTerm2 is updated unless it is open, and `ip` comes from [iproute2mac](https://github.com/brona/iproute2mac).
- **JetBrainsMono Nerd Font** is for macOS and Linux desktops. Servers need none: the terminal you connect from draws the icons.
- Over SSH, copying in nvim and tmux reaches your own clipboard (OSC 52).

## SSH

**SSH tools** install [trzsz](https://github.com/trzsz/trzsz-go), [tssh](https://github.com/trzsz/trzsz-ssh) and [tsshd](https://github.com/trzsz/tsshd). On your own computer `ssh` then runs `tssh`; `command ssh` is the plain one.

| Command | Action |
| --- | --- |
| `ssh` alone | Host menu; in tmux, `Space` picks several and `p` opens each in a pane |
| `tsz FILE...` / `tsz -d DIR` | On the server: download to your `~/Downloads`, also inside tmux |
| `trz` | On the server: upload |
| `sshk HOST` | ssh, copying your key first so later logins need no password |
| `sshf HOST` | ssh with your ssh agent forwarded, see below |

### Push to GitHub from a server

After `sshf HOST`, git on HOST uses the key on your computer for GitHub, `https://github.com/` remotes included. Nothing is stored there, and it lasts while you are connected, also in a tmux started earlier. `DOTFILES_GIT_SSH=0` on HOST keeps git on https.

**Use it only on machines you trust**: anyone with root on HOST can use the agent while you are connected. Add the key with `ssh-add -c` to confirm each use.

### Sessions that survive sleep

For servers you run: open UDP 61001-61999 on the server, and add `#!! UdpMode yes` to the host in `~/.ssh/config`. The session then survives sleep and network changes.

## Shell

`~/.config/dotfiles/env.sh` is loaded from `~/.bashrc`, `~/.zshrc` and the bash login file. It puts `~/.local/bin` and the tools Neovim installs on `PATH`, and adds the `ssh` commands above and fzf:

| Keys | Action |
| --- | --- |
| `Ctrl-R` | Search the history |
| `Ctrl-T` | Insert a file |
| `Alt-C` | Go to a folder |
| `**` then `Tab` | Complete with fzf |
