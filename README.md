# TG WEB GUARD

A minimal Telegram WEB Proxy installer with optional server hardening.

**Status:** Tested on Debian 13 (live VPS). Installation, proxy connectivity and service startup after reboot verified. Other supported OS versions and long-term stability are not yet verified.

## Requirements

- Clean, dedicated VPS running Ubuntu 22.04+ or Debian 12+ (x86_64, systemd)
- Root access and an interactive SSH terminal
- A dedicated domain pointing directly to the server's public IPv4
- At least 2 GiB free disk space on / (1 GiB RAM plus swap recommended)
- An ACME contact email
- Free TCP ports 80, 443, 2398, 8080, 8081 and 8888; no conflicting UDP listeners
- Provider firewall allowing TCP 80/443 and SSH; TCP 2398, 8080, 8081 and 8888 must remain private

## Installation

Run as root in an interactive SSH terminal. Public repository access is required. Review the [bootstrap script](bootstrap.sh) and [installer](install.sh) before running:

```bash
apt-get -o APT::Update::Error-Mode=any update && apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove curl ca-certificates tar gzip util-linux && \
bash -o pipefail -c 'curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh | bash'
```

Enter your domain and email, select security options, and confirm.
If a new UFW firewall is enabled, confirm access from a second SSH session.
The installer prints a private Telegram proxy link after local checks pass. Test it from another network. A WEB Proxy-compatible Telegram client is required; the public link handler may not yet be supported.

If an installation fails after a pending state is saved, resume with:

```bash
bash -o pipefail -c 'curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh | bash -s -- --resume'
```

The original domain and secret are retained. Conflicting or damaged configurations may still require manual repair. Diagnostic logs are saved under `/var/log/tg-web-guard/`.

## Custom landing page

> [!WARNING]
> Use your own `index.html`. The bundled page is only an example. Identical landing pages across deployments can make them easier to recognize. A custom page does not guarantee protection from network blocking.

To replace the landing page after installation:

1. Connect to your VPS via SFTP (for example, using WinSCP) with permission to edit the site directory.
2. Open `/srv/tproxy-site/`.
3. Replace `index.html` with your own self-contained HTML file. Make sure the file is readable by the proxy service.
4. Run as root:

   ```bash
   systemctl restart tproxy-server.service
   ```

Your proxy link remains unchanged.

## Features

- System preflight, DNS verification and retry
- Automatic installation and updates of required APT packages
- Optional system package upgrade without package removals
- Optional APT cleanup with guarded, user-confirmed removal of unused packages; shell history and system logs are preserved
- WEB Proxy, automatic TLS and service startup
- Public landing page from `index.html`
- Optional UFW, network hardening on dedicated hosts, ping blocking, Fail2Ban, SSH hardening and security updates
- Verified pinned upstream components; OS security updates do not upgrade upstream binaries

## License

MIT for the installer. Upstream components and the supplied website retain their respective rights.
