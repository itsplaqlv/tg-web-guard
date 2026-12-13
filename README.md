# TG WEB GUARD

Install [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS and optional server protection in one command.

## Before you start

- Use a clean, dedicated VPS running Debian 12+ or Ubuntu 22.04+ (x86_64, systemd). Only trusted users should have access.
- Allow 2 GiB free on `/`. We recommend 1 GiB RAM plus swap.
- Point your domain to the server's public IPv4. If you have IPv6 records, make sure they work too.
- Have an email address ready for HTTPS. On Ubuntu, Fail2Ban needs the Universe repository.

Allow SSH and TCP 80/443 in your provider's firewall. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free.

Earlier versions were tested on servers running Debian 13 and Ubuntu 26.04. This revision still needs a live test.

## Install

Review [bootstrap.sh](bootstrap.sh) and [install.sh](install.sh). Connect over SSH as root and paste the full block.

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

Enter your domain and email. Answer Y/N or press Enter for the default.

| Option | Default |
| --- | --- |
| Update system packages | Yes |
| Configure the firewall (UFW) | Yes |
| Block ping | Yes, with UFW |
| Enable Fail2Ban | Yes |
| Tighten SSH login limits | No |
| Enable security updates | Yes |
| Remove unused packages and clear the APT cache | Yes |

**Keep your SSH session open.** If you enable a new firewall, open a second connection and confirm within 3 minutes.

Keep your proxy link private. Test it in a compatible Telegram client from another network.

Cleanup removes unused build tools and other unused APT dependencies. Protected packages may remain. Your files, shell history and system logs are left alone. There is no automatic reboot.

## Change the landing page

Use your own page. Identical pages can make servers easier to identify.

Replace `/srv/tproxy-site/index.html` with a readable, self-contained HTML file. Then run this command as root.

```bash
systemctl restart tproxy-server.service
```

Your proxy link stays the same.

## Resume an interrupted installation

If the installer saved your progress, run this as root. Your domain and secret are kept. Choose your options again.

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

Check `/var/log/tg-web-guard/` for errors. Conflicting settings may need manual repair.

## Components and license

The installer checks the MTProxy, Caddy 2.11.9 and Go 1.26.12 downloads. Go is temporary. System updates do not upgrade the proxy binaries or Caddy.

[MIT](LICENSE) covers the installer. Upstream components and the example page retain their respective rights.
