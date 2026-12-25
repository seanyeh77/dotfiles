# Spicetify

Off by default. Themes Spotify's desktop app with [Spicetify](https://spicetify.app) in [Catppuccin](https://github.com/catppuccin/spicetify) Mocha. It is offered where Spotify is installed: on macOS, or on Linux amd64 from a deb, the AUR or flatpak. The snap cannot be changed.

1. Open Spotify once and sign in **before** the first run.
2. Run the installer with Spicetify on, then restart Spotify.
3. Pick the accent in Spotify's Settings: Catppuccin > Accent. Blue matches tmux.

When Spotify updates itself it loses the theme: run the installer again, or `spicetify backup apply`. Turning the item off leaves Spotify as it is; `spicetify restore` undoes the theme.

## Add-ons

Each is a sub-item in the checklist, on by default. One turned off is taken out of Spotify at the next run.

| Add-on | What it adds |
| --- | --- |
| [Marketplace](https://github.com/spicetify/marketplace) | Themes and extensions from inside Spotify |
| lyrics-plus | A lyrics page with a Karaoke tab, where the source has word timing. Netease covers most Chinese, Japanese and Korean songs; turn it on in the page's settings |
| [Spicy Lyrics](https://github.com/Spikerko/spicy-lyrics) | Karaoke lyrics, also in a floating window (Spicy Popup Lyrics in the playback bar) |
| keyboardShortcut | Vim keys |
| fullAppDisplay | Full-screen now playing |
| shuffle+ | Plain shuffle of a whole playlist |
| trashbin | Skips songs and artists you throw away |

**Spicy Lyrics runs code from its author's server** on each start of Spotify, with no pinned version; the Marketplace copy does the same. Do not also install it from Marketplace, or it loads twice.

## How it is installed

- The CLI comes from its GitHub release into `~/.local/opt/spicetify`, with its own update check off. The official installer and that check ask GitHub's API, which fails with `API rate limit exceeded` on a shared IP. A rerun of this installer updates the CLI, Marketplace and the theme.
- On Linux, Spotify's folder is given to you (`sudo chown`), as Spicetify has to write there. Do not make it group-writable instead: other accounts could then change what Spotify runs.
