# TG WEB GUARD

[Русский](README.ru.md)

Installer for [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS, a landing page and configurable server protection.

## Requirements

- Clean, dedicated VPS with Debian 12+ or Ubuntu 22.04+ (x86_64, systemd).
- SSH access as `root`. Local access for trusted users only.
- At least 2 GiB free on `/` and 768 MiB on executable `/var/tmp` or `/tmp`. At least 1 GiB RAM plus swap recommended.
- Domain and email address for TLS certificates.

Point the DNS A record to the server's public IPv4 address. Any AAAA records must point to working IPv6 addresses on the server.

Allow SSH and TCP ports 80 and 443 in the provider firewall. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free (TCP and UDP).

## Installation

> [!IMPORTANT]
> This branch is for development. For regular use, follow the instructions in [main](https://github.com/itsplaqlv/tg-web-guard/tree/main).

Review [bootstrap.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/bootstrap.sh) and [install.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/install.sh), connect via SSH as `root` and run the entire block:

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

1. Enter your domain (without `https://` or a path) and email address.
2. Select the options (`Y` for yes, `N` for no, Enter for the default). Confirm `Proceed` with `Y`.
3. If enabling a new firewall, keep the current SSH session open. Confirm `Second SSH session connected` within 3 minutes only after a second connection succeeds.
4. Save the proxy link and keep it private. Open it in a Telegram client that supports WEB Proxy.

## Options

- System package updates and automatic security updates.
- UFW with optional ping blocking.
- Fail2Ban and SSH hardening.
- Removal of unused APT packages and package cache cleanup.

Fail2Ban requires the Universe repository on Ubuntu. SSH hardening does not change authentication methods. System updates may require a reboot and do not upgrade the proxy or Caddy.

## Landing page

> [!WARNING]
> Use your own `index.html`. The bundled page is an example. Identical pages make servers easier to recognize. A custom page does not guarantee protection from network blocking.

Replace `/srv/tproxy-site/index.html` via SFTP (e.g. WinSCP) with a readable HTML file without external dependencies. Restart the service as `root`:

```bash
systemctl restart tproxy-server.service
```

## Recovery

If installation was interrupted and progress was saved, fix the error and run as `root`:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/dev/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --dev --resume <<<"$s"'
```

The domain and secret are retained. Changing options does not undo previous changes.

Logs: `/var/log/tg-web-guard/`.

## License

The installer uses the [MIT](LICENSE) license. Third-party components and the example page have their own terms of use.
