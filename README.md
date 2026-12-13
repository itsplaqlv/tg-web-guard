# TG WEB GUARD

A minimal Telegram WEB Proxy installer with optional server hardening.

**Tested on:** Debian 13 and Ubuntu 26.04 LTS (live VPS). Installation, proxy connectivity and service startup after reboot verified on both. Subsequent installer changes and other OS versions require further testing.

## Requirements

- Clean, dedicated VPS running Ubuntu 22.04+ or Debian 12+ (x86_64, systemd)
- Root access and an interactive SSH terminal
- A domain with an A record pointing to the server's public IPv4; any AAAA records must point to working server IPv6 addresses
- At least 2 GiB free disk space on / (1 GiB RAM plus swap recommended)
- An ACME contact email
- Free TCP ports 80, 443, 2398, 8080, 8081 and 8888; no conflicting UDP listeners
- Provider firewall allowing TCP 80/443 and SSH; TCP 2398, 8080, 8081 and 8888 must remain private

## Installation

Run as root in an interactive SSH terminal. Review [bootstrap.sh](bootstrap.sh) and [install.sh](install.sh) before running. Copy the entire block:

```bash
bash -c '
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    apt-get -o APT::Update::Error-Mode=any update &&
    DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove curl ca-certificates &&
    update-ca-certificates || exit 1
fi
s=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) &&
[[ -n $s ]] && bash -n <<<"$s" && bash -s <<<"$s"
'
```

Enter your domain and email, select options, and confirm. For a new firewall, keep the first SSH session open and verify a second connection within 3 minutes.

Test the generated proxy link in a WEB Proxy-compatible Telegram client. Keep the link private.

If an installation fails after a pending state is saved, resume with:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

Run as root. The original domain and secret are retained once the recovery state is saved. Conflicting or damaged configurations may require manual repair. Failure logs: `/var/log/tg-web-guard/`.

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

- DNS checks, automatic dependency installation and updates
- WEB Proxy, HTTPS landing page and service autostart
- Optional UFW, network hardening, ping blocking, Fail2Ban and SSH hardening
- Optional OS upgrades, unattended security updates and guarded automatic APT cleanup
- Shell history, system logs and user files are preserved

Based on the pinned [Telegram WEB Proxy installer](https://github.com/telegramdesktop/tproxy-server). New installations use Caddy 2.11.9 and Go 1.26.12 with verified release checksums. OS security updates do not upgrade upstream binaries; existing installations are not automatically upgraded.

## License

MIT for the installer. Upstream components and the supplied website retain their respective rights.
