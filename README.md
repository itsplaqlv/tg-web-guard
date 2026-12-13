# TG WEB GUARD

Install [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) with HTTPS and optional server protection on a clean VPS.

**Tested on:** Debian 13 and Ubuntu 26.04 LTS (earlier revisions). The current revision requires fresh VPS testing.

## Before you start

- Use Debian 12+ or Ubuntu 22.04+ (x86_64, systemd) with 2 GiB free on `/`. We recommend 1 GiB RAM plus swap.
- Point your domain to the server's IPv4 address. If you use IPv6, check that it works too.
- Allow SSH and TCP ports 80 and 443. Keep ports 2398, 8080, 8081 and 8888 private. All six proxy ports must be free.

## Install

Review [bootstrap.sh](bootstrap.sh) and [install.sh](install.sh). Connect over SSH as `root` and paste the full block.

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
3. Keep your proxy link private and test it from another network using a WEB Proxy-compatible Telegram client.

## Defaults

- **Security** — UFW firewall, ping blocking and Fail2Ban. Stricter SSH limits are off. On Ubuntu, Fail2Ban needs Universe.
- **Updates** — Packages are updated during setup. Future security updates are automatic. The proxy and Caddy need separate updates.
- **Cleanup** — APT checks the removal plan, protects critical packages and clears its cache. Unused build tools and obsolete kernels may be removed. The running kernel is protected. Some unused packages may remain.

No automatic reboot. Your files, logs and shell history stay intact.

## Change the landing page

Use your own landing page: identical pages can make deployments easier to recognize. A custom page does not guarantee protection from network blocking.

Replace `/srv/tproxy-site/index.html` with a readable, self-contained HTML file, then run as `root`.

```bash
systemctl restart tproxy-server.service
```

Your proxy link stays the same.

## Resume

If the installer saved your progress, run as `root` and choose your options again.

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/main/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --resume <<<"$s"'
```

Your domain and secret are retained. Check `/var/log/tg-web-guard/` for errors. Conflicting or damaged configurations may need manual repair.

## Components

Pinned Telegram WEB Proxy and MTProxy, Caddy 2.11.9 and temporary Go 1.26.12. Release archives are checksum-checked. Existing proxy installations are not automatically upgraded.

Installer license — [MIT](LICENSE). Upstream components and the example page retain their respective rights.
