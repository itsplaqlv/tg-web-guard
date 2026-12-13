# TG WEB GUARD

Install [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS on a clean VPS.

## Before you start

- Use Debian 12+ or Ubuntu 22.04+ (x86_64, systemd) with 2 GiB free on `/`. We recommend 1 GiB RAM plus swap.
- Point your domain to the server's IPv4 address. If you use IPv6, check that it works too.
- Allow SSH and TCP ports 80 and 443. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free.

## Install

Connect over SSH as `root` and paste the full block.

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

1. Enter your domain and email. Answer **Y/N** or press **Enter** for the default.
2. **Keep SSH open.** If prompted, open a second SSH connection and confirm within 3 minutes.
3. Save your private proxy link and test it in Telegram from another network.

## Defaults

- **Security** — UFW firewall, ping blocking and Fail2Ban. Stricter SSH limits are off. On Ubuntu, Fail2Ban needs Universe.
- **Updates** — Packages are updated during setup. Future security updates are automatic. The proxy and Caddy need separate updates.
- **Cleanup** — APT removes unused packages and clears its cache. Old kernels may be removed. The running kernel stays.

No automatic reboot. Your files, logs and shell history stay intact.

## Change the landing page

Replace `/srv/tproxy-site/index.html` with your own self-contained HTML file, then run as `root`.

```bash
systemctl restart tproxy-server.service
```

## Resume

If the installer saved your progress, run as `root` and choose your options again.

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

Check `/var/log/tg-web-guard/` for errors.

Installer license — [MIT](LICENSE).
