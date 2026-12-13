# TG WEB GUARD

Install Telegram WEB Proxy and optional server protection on a clean VPS.

**Tested on:**

- Debian 13: current installer tested on a live VPS with default options. Proxy connectivity, HTTPS, firewall, Fail2Ban, reboot persistence and APT cache cleanup verified.
- Ubuntu 26.04 LTS: earlier revision tested on a live VPS; current installer not yet retested.

SSH hardening, recovery and actual automatic package removal with the current installer remain untested.

## Requirements

- Ubuntu 22.04+ or Debian 12+ (x86_64, systemd)
- A clean, dedicated VPS with root access over SSH
- At least 2 GiB free disk space on `/` and preferably 1 GiB RAM plus swap
- A domain pointing to the VPS public IPv4 (any AAAA records must point to working server IPv6 addresses)
- An email address for TLS certificates

Allow SSH and TCP 80/443 in your provider's firewall. TCP 2398, 8080, 8081 and 8888 must remain private. All six proxy ports must be free, with no conflicting UDP listeners.

## Installation

Review [bootstrap.sh](bootstrap.sh) and [install.sh](install.sh). Copy the entire block into your root SSH terminal:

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

Enter your domain and email, choose your options and confirm.

If you enable a new firewall, keep the current SSH session open and confirm a second connection within 3 minutes.

Open the generated link in a WEB Proxy-compatible Telegram client and test it from another network. Keep the link private.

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
| Clean up system after installation | Yes |

Dependencies, HTTPS certificates, backend port protection and proxy service autostart are configured automatically.

Cleanup checks the package removal plan before APT makes changes. Shell history and system logs are not cleared. System updates do not trigger an automatic reboot.

## Custom landing page

> [!WARNING]
> Use your own `index.html`. The bundled page is only an example. Identical landing pages can make deployments easier to recognize. A custom page does not guarantee protection from network blocking.

1. Connect to your VPS via SFTP (e.g. WinSCP).
2. Open `/srv/tproxy-site/`.
3. Replace `index.html` with your own readable, self-contained HTML file.
4. Run as root:

   ```bash
   systemctl restart tproxy-server.service
   ```

Your proxy link stays the same.

## Recovery

If installation fails after the recovery state is saved, run as root:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

The domain and secret are retained. Damaged or conflicting configurations may need manual repair.

Failure logs: `/var/log/tg-web-guard/`.

## Components

Based on a pinned revision of [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server), with MTProxy, Caddy 2.11.9 and Go 1.26.12. Downloaded release archives are checksum-checked. Go is removed with the temporary build files.

Automatic OS security updates do not upgrade these upstream binaries. Existing proxy installations are not automatically upgraded.

## License

MIT for the installer. Upstream components and the supplied website retain their respective rights.
