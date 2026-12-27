# Cloudflare

Command-line tools for Cloudflare, each a sub-item in the checklist. They are installed without sudo and updated when you run the installer again.

| Tool | Use | Installed |
| --- | --- | --- |
| [cloudflared](https://github.com/cloudflare/cloudflared) | Cloudflare Tunnel, below | Linux: `~/.local/bin`; macOS: Homebrew |
| [Wrangler](https://developers.cloudflare.com/workers/wrangler/) | Develop and deploy Workers | npm, in `~/.local/opt/wrangler` |
| [cf](https://developers.cloudflare.com/cf/) | The Cloudflare CLI, for the account and every product | npm, in `~/.local/opt/cf` |

Each has a sign-in of its own, which the installer offers at the end. Later:

```bash
cloudflared tunnel login
wrangler login            # on a server: wrangler login --device
cf auth login
```

On a server they print a page to open on your own computer.

## Cloudflare Tunnel

A tunnel makes a service on this machine reachable from the internet over an outgoing connection, without opening a port.

### Without an account

```bash
cloudflared tunnel --url http://localhost:8080
```

This prints a random `trycloudflare.com` address that works until you stop the command. Anyone who has the address can open it.

### On your own domain

The domain has to be on Cloudflare. Sign in first with `cloudflared tunnel login`.

```bash
cloudflared tunnel create NAME
cloudflared tunnel route dns NAME app.example.com
cloudflared tunnel run --url http://localhost:8080 NAME
```

`~/.cloudflared` then holds the account certificate (`cert.pem`) and a credentials file for each tunnel. Keep both private.

A tunnel made in the Cloudflare dashboard needs no sign-in here: it runs with the token shown there. The installer does not start a tunnel or set up a service.
