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

Run as root in an interactive SSH terminal. Review the [bootstrap script](bootstrap.sh) and [installer](install.sh) before running:

```bash
apt-get update && apt-get install -y curl ca-certificates && \
curl -fsSL https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh -o /tmp/tg-web-guard-bootstrap.sh && \
bash /tmp/tg-web-guard-bootstrap.sh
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
