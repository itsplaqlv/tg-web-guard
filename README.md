# TG WEB GUARD

A minimal Telegram WEB Proxy installer with optional server hardening.

**Status:** In development. The installer is not available yet.

## Requirements

- Ubuntu 22.04+ or Debian 12+ (x86_64)
- Root access
- A domain pointing to your server
- Available TCP ports 80 and 443

## Installation

Once the installer is available, run from the repository directory:

```bash
sudo bash install.sh
```

Enter your domain, select your security options, and confirm the installation.
The installer is intended to print your Telegram proxy link when finished.

## Features

- Telegram WEB Proxy with automatic TLS and service startup
- Optional firewall configuration
- Optional ICMP echo (ping) blocking
- Optional Fail2Ban
- Optional SSH hardening
- Optional automatic security updates

## License

MIT (planned)
