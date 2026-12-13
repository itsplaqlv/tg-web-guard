# TG WEB GUARD

A minimal Telegram WEB Proxy installer with optional server hardening.

**Status:** Experimental. Syntax checked; not yet tested on a live VPS.

## Requirements

- Ubuntu 22.04+ or Debian 12+ (x86_64, systemd)
- Root access and an interactive SSH terminal
- A dedicated domain pointing directly to the server's public IPv4
- An ACME contact email
- Free TCP ports 80, 443, 2398, 8080, 8081 and 8888; no conflicting UDP listeners
- Provider firewall allowing TCP 80/443 and SSH; backend ports must stay private

## Installation

Run as root in an interactive SSH terminal. The repository must be public for this command to work.
Review the source before running it.

```bash
bash -c 'set -e; umask 077; if ! command -v curl >/dev/null || [ ! -s /etc/ssl/certs/ca-certificates.crt ]; then apt-get update && apt-get install -y curl ca-certificates || exit 1; fi; d=$(mktemp -d); trap "rm -rf -- \"$d\"" EXIT; curl -fsSL --proto =https --proto-redir =https https://github.com/itsplaqlv/tg-web-guard/archive/refs/heads/main.tar.gz -o "$d/source.tar.gz"; tar -xzf "$d/source.tar.gz" -C "$d"; bash "$d/tg-web-guard-main/install.sh"'
```

Enter your domain and email, select security options, and confirm.
The installer prints a private Telegram proxy link after local checks pass.

## Features

- Optional system package upgrade before installation
- Optional APT cleanup after installation
- WEB Proxy, automatic TLS and service startup
- Public landing page from `index.html`
- Optional UFW, ping blocking, Fail2Ban, SSH hardening and security updates

## License

MIT for the installer. Upstream components and the supplied website retain their respective rights.
