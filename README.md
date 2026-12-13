# TG WEB GUARD

Install [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS and optional server protection.

## Requirements

- Clean, dedicated VPS running Debian 12+ or Ubuntu 22.04+ (x86_64, systemd).
- Root access via SSH.
- At least 2 GiB free disk space on `/`. Recommended: 1 GiB RAM plus swap.
- Domain pointing to the server's public IPv4 address. Any AAAA records must point to working IPv6 addresses on the server.
- Email address for TLS certificates.
- SSH and TCP ports 80 and 443 allowed in the provider firewall. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free, including UDP.

## Installation

Review [bootstrap.sh](bootstrap.sh) and [install.sh](install.sh). Connect via SSH as `root` and run the entire block.

```bash
bash -c '
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    apt-get -o APT::Update::Error-Mode=any update &&
    DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove --no-install-recommends curl ca-certificates &&
    update-ca-certificates || exit 1
fi
s=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) &&
[[ -n $s ]] && bash -n <<<"$s" && bash -s <<<"$s"
'
```

Enter your domain and email, select the options and confirm. Press Enter to accept the default answer.

When enabling a new firewall, keep the current SSH session open and confirm a second connection within 3 minutes.

Keep the generated proxy link private. Check the connection from another network using a WEB Proxy-compatible Telegram client.

## Options

| Option | Default |
| --- | --- |
| Update system packages | Yes |
| Configure UFW | Yes |
| Block ping | Yes, with UFW |
| Enable Fail2Ban | Yes |
| Enable SSH hardening | No |
| Enable security updates | Yes |
| Clean up unused packages and APT cache | Yes |

Fail2Ban requires the Universe repository on Ubuntu.

Cleanup checks the APT removal plan and protects the running kernel and critical packages. Unused build tools and obsolete kernels may be removed. Some unused packages may remain.

The installer does not clear shell history or system logs. No automatic reboot.

## Landing page

Replace `/srv/tproxy-site/index.html` with your own readable, self-contained HTML file. Run as `root`:

```bash
systemctl restart tproxy-server.service
```

The proxy link stays the same. Identical landing pages can make servers easier to recognize. A custom page does not guarantee protection from network blocking.

## Recovery

To resume an interrupted installation with saved progress, run as `root`:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

The domain and secret are retained. Select the installation options again. Damaged or conflicting configurations may require manual repair.

Diagnostic logs: `/var/log/tg-web-guard/`.

## Components

- Telegram WEB Proxy and MTProxy (pinned revisions).
- Caddy 2.11.9.
- Go 1.26.12 (temporary build dependency).

Release archives are checksum-checked. System security updates do not upgrade the proxy binaries or Caddy. Existing proxy installations are not automatically upgraded.

## License

[MIT](LICENSE) for the installer. Upstream components and the example page retain their respective rights.
