# TG WEB GUARD

**English** · [Русский](README.ru.md)

Automated installation of [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS and optional server protection.

**Version:** [dev · development](https://github.com/itsplaqlv/tg-web-guard/tree/dev) · **Related:** [TG WS Guard](https://github.com/itsplaqlv/tg-ws-guard)

## Requirements

- Clean, dedicated VPS running Debian 12+ or Ubuntu 22.04+ (x86_64, systemd).
- Root access via SSH. Only trusted users should have local access to the server.
- At least 2 GiB free disk space on `/` and 768 MiB on an executable `/var/tmp` or `/tmp`. Recommended: at least 1 GiB RAM plus swap.
- Domain name and email address for TLS certificates.

Create a DNS A record pointing to the server's public IPv4 address. If you have AAAA records, they must point to working IPv6 addresses on the server. DNS must resolve directly to the server.

Allow your SSH port and TCP ports 80 and 443 in the provider firewall. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free (TCP and UDP).

## Installation

> [!IMPORTANT]
> Testing version from the `dev` branch. The branch contents may change. For a stable installation, use the [v1.0 release](https://github.com/itsplaqlv/tg-web-guard/releases/tag/v1.0).

Review [bootstrap.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/bootstrap.sh) and [install.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/install.sh). Connect via SSH as `root` (for example, `ssh root@SERVER_IP`) and run the entire block. Missing basic dependencies are installed before the setup prompts. The `main` branch contains stable releases; development takes place in `dev`.

```bash
bash -c '
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    apt-get -o APT::Update::Error-Mode=any update &&
    DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove --no-install-recommends curl ca-certificates &&
    update-ca-certificates || exit 1
fi
s=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/dev/bootstrap.sh) &&
[[ -n $s ]] && bash -n <<<"$s" && bash -s -- --dev <<<"$s"
'
```

1. Enter your domain (`Domain`, without `https://` or a path) and email (`ACME email`).
2. Select the options. Enter `Y` for yes, `N` for no, or press Enter to accept the default.
3. Enter `Y` at `Proceed` to start the installation.
4. If enabling a new firewall, keep the current SSH session open. Open a second SSH connection and confirm `Second SSH session connected` within 3 minutes, only after it succeeds.
5. Save the private proxy link and open it in a WEB Proxy-compatible Telegram client. Check the connection from another network.

## Options

Defaults for a fresh installation:

| Option | Default |
| --- | --- |
| Update system packages | Yes |
| Configure firewall (UFW) | Yes |
| Block ping requests | Yes, with UFW |
| Enable Fail2Ban | Yes |
| Enable SSH hardening | No |
| Enable security updates | Yes |
| Remove unused APT packages and clear the package cache | Yes |

Fail2Ban requires the Universe repository on Ubuntu. SSH hardening limits login attempts and login time and prohibits empty passwords. It does not change the enabled authentication methods.

Cleanup checks the APT removal plan and protects the running kernel and critical packages. Unused build tools and obsolete kernels may be removed. Some unused packages may remain.

The installer does not clear shell history or system logs. System updates may require a manual reboot.

## Configuration

### Landing page

> [!WARNING]
> Use your own `index.html`. The bundled page is only an example. Identical landing pages can make servers easier to recognize. A custom page does not guarantee protection from network blocking.

Use SFTP (for example, WinSCP) to replace `/srv/tproxy-site/index.html` with your own readable, self-contained HTML file. Then run as `root`:

```bash
systemctl restart tproxy-server.service
```

The proxy link stays the same.

## Recovery

If an interrupted installation from `dev` has saved progress, run as `root`:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/dev/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --dev --resume <<<"$s"'
```

The domain and secret are retained. Select the options again. Defaults may differ from a fresh installation. Selecting No does not undo changes already made. Damaged or conflicting configurations may require manual repair.

Diagnostic logs: `/var/log/tg-web-guard/`.

## Components

- Telegram WEB Proxy and MTProxy (pinned revisions).
- Caddy 2.11.9.
- Go 1.26.12 (temporary build dependency).

Release archives are checksum-checked. System security updates do not upgrade the proxy binaries or Caddy. Existing proxy installations are not automatically upgraded.

## License

[MIT](LICENSE) for the installer. Upstream components and the example page retain their respective rights.
