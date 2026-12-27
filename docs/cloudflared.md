# cloudflared

[cloudflared](https://github.com/cloudflare/cloudflared) runs Cloudflare Tunnel: it makes a service on this machine reachable from the internet over an outgoing connection, without opening a port. It is installed without sudo, on Linux in `~/.local/bin`, on macOS from Homebrew, and is updated when you run the installer again.

## Without an account

```bash
cloudflared tunnel --url http://localhost:8080
```

This prints a random `trycloudflare.com` address that works until you stop the command. Anyone who has the address can open it.

## On your own domain

The domain has to be on Cloudflare. The installer offers the sign-in at the end; later it is the first command here. On a server it prints a page to open on your own computer.

```bash
cloudflared tunnel login
cloudflared tunnel create NAME
cloudflared tunnel route dns NAME app.example.com
cloudflared tunnel run --url http://localhost:8080 NAME
```

`~/.cloudflared` then holds the account certificate (`cert.pem`) and a credentials file for each tunnel. Keep both private.

A tunnel made in the Cloudflare dashboard needs no sign-in here: it runs with the token shown there. The installer does not start a tunnel or set up a service.
