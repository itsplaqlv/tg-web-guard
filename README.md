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

Clone this repository (GitHub access is required while it is private), then run:

```bash
sudo bash install.sh
```

Enter your domain and email, select security options, and confirm.
The installer prints a private Telegram proxy link after local checks pass.

## Features

- WEB Proxy, automatic TLS and service startup
- Public landing page from `index.html`
- Optional UFW, ping blocking, Fail2Ban, SSH hardening and security updates

## Notes

Uses a pinned revision of [tproxy-server](https://github.com/telegramdesktop/tproxy-server).
Requires a WEB Proxy-compatible Telegram client; the public link handler may not yet be supported.
Existing proxy/web-server deployments and conflicting ports are rejected.
Existing UFW rules are preserved; other firewalls and VPN configurations require manual review.
A new firewall requires confirmation from a second SSH session.
SSH hardening does not disable password or root authentication.
Ping blocking applies to the host, including VPN interfaces; IPv6 depends on kernel support.
The DNS check uses a public IP lookup. No project telemetry is collected.

## License

MIT for the installer. Upstream components and the supplied website retain their respective rights.
