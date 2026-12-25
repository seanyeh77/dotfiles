# Tailscale

Off by default. When turned on, the installer asks:

1. **Control server**: Enter for Tailscale, or the URL of your [Headscale](https://headscale.net). It is remembered in `~/.config/dotfiles/tailscale`.
2. **Name** of this machine on the tailnet, before its first connection. Enter keeps the host name.

At the end it prints a URL to sign in; Headscale shows the command its admin has to run. Set `TAILSCALE_AUTHKEY` to connect without a browser.

- **Tailscale SSH** is a sub-item: others on the tailnet can ssh in, as its ACLs allow.
- On Linux you become the operator, so `tailscale up`, `down` and `status` need no sudo.
- With the macOS app, a new shell has the `tailscale` command too.
- A rerun switches only Tailscale SSH and, with `TAILSCALE_HOSTNAME`, the name. To change servers, run `tailscale logout` first, then the installer with `DOTFILES_ASK=1`.

## Without sudo

On Linux without sudo, `tailscaled` runs as you, from `~/.local/share/tailscale`. After a reboot a new shell starts it again. Check that the server allows programs that keep running after you log out.

Others reach this machine as usual. Programs here reach the tailnet through `tsproxy`:

```bash
tsproxy ssh HOST          # also scp, sftp and rsync
tsproxy curl http://HOST:8080
```

`tailscale daemon start | stop | restart | status | log` controls it. After `stop`, a new shell does not start it.
