#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export LC_ALL=C DEBIAN_FRONTEND=noninteractive

UPSTREAM=c8adb8b7c6b7fc46c12ae3acb68be9070c26a8e8
work=''
rollback=''
ufw_backup=''
log=''
resume=n
retry_upstream=n
resume_clean=n
state=/var/lib/tg-web-guard/pending-domain
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
    green=$'\033[32m'; yellow=$'\033[33m'; red=$'\033[31m'; reset=$'\033[0m'
else
    green=''; yellow=''; red=''; reset=''
fi
ok() { printf '%s[OK]%s %s\n' "$green" "$reset" "$*"; }
warn() { printf '%s[!]%s %s\n' "$yellow" "$reset" "$*" >&2; }
die() {
    printf '%s[ERROR]%s %s\n' "$red" "$reset" "$*" >&2
    if [[ -n $log ]]; then printf '[ERROR] %s\n' "$*" >>"$log"; fi
    exit 1
}
cleanup() {
    local rc=$?
    trap - EXIT
    if [[ -n $ufw_backup ]]; then
        if ufw --force disable >/dev/null 2>&1; then
            if [[ -n $rollback ]]; then systemctl stop "$rollback.timer" >/dev/null 2>&1 || true; fi
            if cp -a "$ufw_backup/ufw/." /etc/ufw/ && cp -a "$ufw_backup/default-ufw" /etc/default/ufw; then
                warn 'New firewall disabled; original UFW configuration restored.'
            else
                warn 'Could not restore UFW configuration; inspect it before retrying.'
            fi
        else
            warn 'Could not disable the new firewall; the rollback timer was left active if scheduled.'
        fi
    fi
    [[ -z $work ]] || rm -rf -- "$work"
    if [[ -n $log ]]; then
        if ((rc != 0)); then
            warn "Diagnostic log: $log"
            if [[ -f $state ]]; then warn 'A pending installation may be resumed with --resume.'; fi
        else
            rm -f -- "$log"
        fi
    fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
trap 'die "Installation failed at line $LINENO. Inspect local service logs."' ERR
ask() {
    local prompt=$1 default=$2 answer hint='y/N'
    [[ $default == y ]] && hint='Y/n'
    while true; do
        printf '%s? [%s]: ' "$prompt" "$hint"
        read -r -u 3 answer || die 'Input closed.'
        case ${answer,,} in
            y|yes) return 0;; n|no) return 1;;
            '') [[ $default == y ]] && return 0; return 1;;
        esac
    done
}
field() {
    printf '%s: ' "$1" >&2
    IFS= read -r -u 3 REPLY || die 'Input closed.'
}
active() { systemctl is-active --quiet "$1"; }
run() {
    local attempt=1
    if [[ $1 == apt-get ]]; then
        shift
        set -- apt-get -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 "$@"
    fi
    until "$@" >"$work/command.log" 2>&1; do
        if [[ $1 == apt-get && $attempt -lt 7 ]] &&
            grep -Eq 'Could not get lock /var/lib/apt/lists/lock|Unable to lock directory /var/lib/apt/lists/' "$work/command.log"; then
            warn 'APT package lists are busy; retrying.'
            attempt=$((attempt + 1))
            sleep 5
            continue
        fi
        [[ -z $log ]] || cat "$work/command.log" >>"$log"
        die "Command failed: $1. Check the diagnostic log."
    done
}

apt_ready=n
declare -A checked_packages=()
package_installed() {
    local status
    status=$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) || return 1
    [[ $status == installed ]]
}
ensure_packages() {
    local pkg
    local -a pending=()
    for pkg in "$@"; do
        [[ -v checked_packages[$pkg] ]] || pending+=("$pkg")
    done
    if ((${#pending[@]})); then
        if [[ $apt_ready == n ]]; then
            run apt-get -o APT::Update::Error-Mode=any update
            apt_ready=y
        fi
        printf 'Checking dependencies: %s\n' "${pending[*]}"
        run apt-get install -y --no-remove --no-install-recommends "${pending[@]}"
        for pkg in "${pending[@]}"; do
            package_installed "$pkg" || die "Dependency not installed: $pkg."
            checked_packages[$pkg]=1
        done
    fi
}
require_commands() {
    local cmd
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null || die "Required command unavailable: $cmd. Check the system packages and PATH."
    done
}

check_firewall_listeners() {
    local proto addr peer processes port known p current
    current=$(ss -H -lntup) || die 'Cannot inspect listening sockets.'
    while read -r proto _ _ _ addr peer processes; do
        [[ -z $addr || $addr == 127.* || $addr == '[::1]:'* || $addr == '::1:'* ]] && continue
        port=${addr##*:}; known=n
        for p in "${ssh_ports[@]}"; do [[ $proto == tcp && $port == "$p" ]] && known=y; done
        if [[ $proto == udp && ( $port == 68 || $port == 546 ) && $processes =~ (systemd-network|dhclient|dhcpcd|NetworkManager) ]]; then known=y; fi
        [[ $known == y ]] || die "Other listener detected ($proto $addr). Re-run with firewall disabled."
    done <<<"$current"
}
sync_ufw_sysctl() {
    local file=$1 ufw_sysctl
    ufw_sysctl=$(unset IPT_SYSCTL; source /etc/default/ufw; printf '%s' "${IPT_SYSCTL:-}")
    [[ -z $ufw_sysctl || -f $ufw_sysctl ]] || die 'UFW sysctl configuration not found.'
    if [[ -n $ufw_sysctl ]]; then
        run python3 - "$ufw_sysctl" "$file" <<'PY'
import os
import pathlib
import stat
import sys
import tempfile

path = pathlib.Path(sys.argv[1]).resolve(strict=True)
info = path.stat()
if not stat.S_ISREG(info.st_mode) or info.st_uid != 0:
    raise RuntimeError("Untrusted UFW sysctl configuration")
keys = {}
for line in pathlib.Path(sys.argv[2]).read_text().splitlines():
    key, value = line.split("=", 1)
    keys[key.strip()] = value.strip()
original = path.read_text()
lines = []
for line in original.splitlines(keepends=True):
    key, sep, _ = line.partition("=")
    key = key.strip().lstrip("-").strip().replace("/", ".")
    if sep and key in keys:
        continue
    lines.append(line)
updated = "".join(lines)
if updated and not updated.endswith("\n"):
    updated += "\n"
updated += "".join(f"{key.replace('.', '/')}={value}\n" for key, value in keys.items())
if updated != original:
    fd, temp = tempfile.mkstemp(prefix=".tg-web-guard-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as out:
            os.fchown(out.fileno(), info.st_uid, info.st_gid)
            os.fchmod(out.fileno(), stat.S_IMODE(info.st_mode))
            out.write(updated)
        os.replace(temp, path)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
PY
    fi
}
verify_sysctl() {
    local key separator value
    while read -r key separator value; do
        [[ $separator == = && $(sysctl -n "$key") == "$value" ]] || die "Sysctl setting not applied: $key."
    done <"$1"
}
apply_sysctl() {
    sync_ufw_sysctl "$1"
    run sysctl -p "$1"
    verify_sysctl "$1"
}
check_resources() {
    local disk memory sync
    disk=$(df -Pk / | awk 'NR==2 {print $4}')
    [[ $disk =~ ^[0-9]+$ ]] && ((disk >= 2097152)) || die 'At least 2 GiB free on / is required; free space and retry.'
    memory=$(awk '/^(MemTotal|SwapTotal):/ {sum+=$2} END {print sum+0}' /proc/meminfo)
    if ((memory < 1048576)); then warn 'Less than 1 GiB RAM plus swap; upstream compilation may fail.'; fi
    sync=$(timedatectl show -p NTPSynchronized --value 2>/dev/null || true)
    [[ $sync == yes ]] || warn 'System time synchronization not confirmed. Check the clock before TLS issuance.'
}
check_dns() {
    local probe public_ip='' reply a_records aaaa_records local_v6
    for probe in https://api.ipify.org https://icanhazip.com; do
        public_ip=$(curl -4fsS --noproxy '*' --proto '=https' --max-time 10 "$probe" 2>/dev/null) || { public_ip=''; continue; }
        [[ $public_ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] && break
        public_ip=''
    done
    if [[ ! $public_ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then warn 'Cannot determine public IPv4; check internet access.'; return 1; fi
    if ! reply=$(dig +time=5 +tries=2 +noall +comments +answer A "$domain"); then
        warn 'DNS lookup failed.'; return 1
    fi
    if ! grep -q 'status: NOERROR,' <<<"$reply"; then
        warn "DNS A lookup failed: $(sed -n 's/.*status: \([^,]*\),.*/\1/p' <<<"$reply")"; return 1
    fi
    a_records=$(awk '$4=="A" {print $5}' <<<"$reply" | sort -u)
    if [[ $a_records != "$public_ip" ]]; then
        warn 'DNS A record missing or does not match this server.'
        printf 'Server IP: %s\nDomain IP: %s\n' "$public_ip" "${a_records:-none}" >&2
        return 1
    fi
    if ! reply=$(dig +time=5 +tries=2 +noall +comments +answer AAAA "$domain") || ! grep -q 'status: NOERROR,' <<<"$reply"; then
        warn 'DNS AAAA lookup failed.'; return 1
    fi
    aaaa_records=$(awk '$4=="AAAA" {print $5}' <<<"$reply")
    if [[ -n $aaaa_records ]]; then
        local_v6=$(ip -6 -o addr show scope global | awk '{sub(/\/.*/,"",$4); print $4}') || return 1
        if ! python3 -c 'import ipaddress,sys; local={ipaddress.IPv6Address(a) for a in sys.argv[1].split()}; sys.exit(not all(ipaddress.IPv6Address(a) in local for a in sys.argv[2].split()))' "$local_v6" "$aaaa_records"; then
            warn 'DNS AAAA record does not match a local IPv6 address.'; return 1
        fi
    fi
    return 0
}

printf '%sTG WEB GUARD%s\n\n' "$green" "$reset"
[[ $EUID -eq 0 ]] || die 'Run with sudo bash install.sh.'
[[ -r /etc/os-release ]] || die 'Unsupported operating system.'
source /etc/os-release
require_commands apt-get dpkg dpkg-query systemctl uname mkdir mktemp dirname rm flock
case $ID in
    ubuntu) minimum=22.04;; debian) minimum=12;; *) die 'Use Ubuntu or Debian.';;
esac
dpkg --compare-versions "$VERSION_ID" ge "$minimum" || die "Requires $ID $minimum or newer."
[[ $(uname -m) == x86_64 ]] || die 'Only x86_64 is supported by upstream.'
[[ -d /run/systemd/system ]] || die 'A systemd host is required.'
exec 3<>/dev/tty || die 'An interactive terminal is required.'
exec 9>/run/lock/tg-web-guard.lock
flock -n 9 || die 'Another installation is running.'
[[ $# -le 1 ]] || die 'Usage: bash install.sh [--resume]'
if [[ $# -eq 1 ]]; then
    [[ $1 == --resume ]] || die 'Usage: bash install.sh [--resume]'
    [[ -f $state && ! -L $state && $(stat -c '%u:%a' "$state") == 0:600 ]] || die 'No trusted pending installation found.'
    mapfile -t pending <"$state"
    case ${#pending[@]} in
        1) ;;
        3) retry_upstream=y;;
        *) die 'Invalid pending installation state.';;
    esac
    resume=y
fi
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
[[ -f $root/index.html && -r $root/index.html ]] || die 'index.html must be next to install.sh.'

if [[ $resume == n ]]; then
[[ ! -e $state && ! -L $state ]] || die 'A pending installation exists. Use --resume.'
for path in /etc/caddy /usr/local/bin/caddy /etc/systemd/system/caddy.service /etc/tproxy-server /etc/mtproxy /opt/MTProxy /srv/tproxy-site /usr/local/bin/tproxy-server; do
    [[ ! -e $path && ! -L $path ]] || die "Existing $path; use a clean proxy host or integrate manually."
done
for service in caddy.service nginx.service apache2.service mtproxy.service tproxy-server.service; do
    ! active "$service" || die "$service is already active."
done
fi
if [[ $resume == y ]]; then
    domain=${pending[0]}
    printf 'Domain: %s\n' "$domain"
    if [[ $retry_upstream == y ]]; then
        email=${pending[1]}
        secret=${pending[2]}
        [[ $secret =~ ^[0-9a-f]{32}$ ]] || die 'Invalid pending secret.'
        for service in nginx.service apache2.service; do
            ! active "$service" || die "$service is already active."
        done
        resume_clean=y
        for path in /etc/caddy /usr/local/bin/caddy /etc/systemd/system/caddy.service /etc/tproxy-server /etc/mtproxy /opt/MTProxy /srv/tproxy-site /usr/local/bin/tproxy-server; do
            if [[ -e $path || -L $path ]]; then resume_clean=n; fi
        done
        for service in caddy.service mtproxy.service tproxy-server.service tproxy-firewall.service; do
            if active "$service"; then resume_clean=n; fi
        done
    else
        [[ -f /etc/tproxy-server/config.json && -f /etc/tproxy-server/profiles.json && -f /srv/tproxy-site/index.html ]] || die 'Pending proxy configuration is incomplete.'
    fi
else
    field 'Domain'; domain=${REPLY,,}
    field 'ACME email'; email=$REPLY
fi
[[ ${#domain} -le 253 && $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || die 'Enter a DNS hostname without https:// or a path.'
if [[ $resume == n || $retry_upstream == y ]]; then
    [[ $email =~ ^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die 'Enter a valid contact email.'
fi
firewall=n; ping=n; ban=n; ssh=n; updates=n; upgrade=n; tidy=n
upgrade_default=y
[[ $resume == n ]] || upgrade_default=n
if ask 'Update system packages' "$upgrade_default"; then upgrade=y; fi
firewall_default=y
if [[ $resume == y && $resume_clean == n ]] && ! { command -v ufw >/dev/null && ufw status | grep '^Status: active$' >/dev/null; }; then
    firewall_default=n
fi
if ask 'Configure firewall' "$firewall_default"; then firewall=y; if ask 'Block ping requests' y; then ping=y; fi; fi
if ask 'Enable Fail2Ban' y; then ban=y; fi
if ask 'Enable SSH hardening' n; then ssh=y; fi
if ask 'Enable security updates' y; then updates=y; fi
if ask 'Clean up system after installation' y; then tidy=y; fi

if [[ $upgrade == y ]]; then
    warn 'Updates may restart services. No automatic reboot.'
fi
warn 'Provider firewall: allow SSH and TCP 80/443 only.'
warn 'Existing firewall rules retained; backend rules added.'
if [[ $retry_upstream == y ]]; then warn 'Resuming the pending upstream installation; proxy services may restart.'; fi
ask 'Proceed' n || { printf 'Cancelled.\n'; exit 0; }

work=$(mktemp -d /tmp/tg-web-guard.XXXXXXXX)
install -d -m 0700 /var/log/tg-web-guard
log=$(mktemp /var/log/tg-web-guard/install.XXXXXXXX.log)
cat >"$work/apt.conf" <<'APT'
DPkg::Lock::Timeout "120";
Acquire::Retries "3";
APT::Update::Error-Mode "any";
APT::Get::Remove "false";
Dpkg::Options { "--force-confdef"; "--force-confold"; };
APT
export APT_CONFIG="$work/apt.conf"
check_resources
ensure_packages iproute2 util-linux procps ca-certificates curl bind9-dnsutils python3
require_commands ss ip flock sysctl systemd-run dig curl python3
while ! check_dns; do
    ask 'Retry DNS check' y || die 'DNS verification failed. Fix DNS and run again.'
done
ok 'DNS verification'
if [[ $resume == y ]]; then
    if [[ -e /etc/tproxy-server/config.json ]]; then
        python3 -I -c 'import json,sys; c=json.load(open("/etc/tproxy-server/config.json")); sys.exit(c.get("public_hostname") != sys.argv[1] or bool(c.get("base_path")))' "$domain" || die 'Existing proxy configuration differs from pending state.'
    fi
    if [[ -e /etc/tproxy-server/profiles.json ]]; then
        existing_secret=$(python3 -I -c 'import json; print(json.load(open("/etc/tproxy-server/profiles.json"))["profiles"][0]["secret"])') || die 'Existing proxy credentials could not be read.'
        [[ $existing_secret =~ ^[0-9a-f]{32}$ ]] || die 'Invalid existing proxy secret.'
        if [[ $retry_upstream == y ]]; then
            [[ $existing_secret == "$secret" ]] || die 'Existing proxy secret differs from pending state.'
        else
            secret=$existing_secret
        fi
    fi
fi
if [[ $firewall == y ]]; then
    ensure_packages iptables
    require_commands iptables-save ip6tables-save
fi
listeners=$(ss -H -lntu)
if [[ $resume == n || $resume_clean == y ]] && awk '$5 ~ /:(80|443|2398|8080|8081|8888)$/ {found=1} END {exit !found}' <<<"$listeners"; then
    die 'A required TCP/UDP port is already in use (80, 443, 2398, 8080, 8081, 8888).'
fi

mapfile -t ssh_ports < <(ss -H -ltnp | awk '/"sshd"/ {sub(/^.*:/,"",$4); print $4}' | sort -un)
if active ssh.socket; then
    while read -r endpoint _; do
        port=${endpoint##*:}
        if [[ $port =~ ^[0-9]+$ && $port -ge 1 && $port -le 65535 ]]; then ssh_ports+=("$port"); fi
    done < <(systemctl show ssh.socket -p Listen --value | sed 's/ (Stream) / (Stream)\n/g')
fi
if [[ -n ${SSH_CONNECTION:-} ]]; then
    read -r _ _ _ session_port <<<"$SSH_CONNECTION"
    if [[ $session_port =~ ^[0-9]+$ && $session_port -ge 1 && $session_port -le 65535 ]]; then ssh_ports+=("$session_port"); fi
fi
if ((${#ssh_ports[@]})); then mapfile -t ssh_ports < <(printf '%s\n' "${ssh_ports[@]}" | sort -un); fi
ufw_mode=none
if [[ $firewall == y ]]; then
    if command -v ufw >/dev/null && ufw status | grep '^Status: active$' >/dev/null; then
        ufw_mode=existing
        if active nftables.service || systemctl is-enabled --quiet nftables.service; then
            die 'UFW and nftables.service are both configured. Resolve the firewall conflict manually.'
        fi
        warn 'Existing UFW rules and default policies will be preserved.'
    else
        ufw_mode=new
        [[ $resume == n || $resume_clean == y ]] || die 'Cannot initialize a new UFW firewall on a partial proxy installation; resume with firewall disabled.'
        if active nftables.service || systemctl is-enabled --quiet nftables.service; then
            die 'nftables.service is active or enabled. Configure the firewall manually to avoid conflicts.'
        fi
        ((${#ssh_ports[@]})) || die 'Cannot identify the SSH port. Re-run with firewall disabled.'
        [[ $(sysctl -n net.ipv4.ip_forward) == 0 && $(sysctl -n net.ipv6.conf.all.forwarding 2>/dev/null || echo 0) == 0 ]] || die 'IP forwarding is active. Configure the existing VPN firewall manually.'
        check_firewall_listeners
        for tool in iptables-save ip6tables-save iptables-legacy-save ip6tables-legacy-save; do
            if command -v "$tool" >/dev/null; then
                rules=$("$tool") || die "Cannot inspect $tool."
                if grep -Eq '^(-A |:[^ ]+ (DROP|REJECT) )' <<<"$rules"; then die 'Existing firewall rules detected. Configure them manually.'; fi
            fi
        done
        if command -v nft >/dev/null; then
            rules=$(nft list ruleset) || die 'Cannot inspect nftables.'
            [[ -z $rules ]] || die 'Existing nftables rules detected. Configure them manually.'
        fi
        if command -v ufw >/dev/null; then
            added=$(ufw show added) || die 'Cannot inspect UFW.'
            if grep -q '^ufw ' <<<"$added"; then die 'Inactive UFW has saved rules. Configure it manually.'; fi
        fi
        [[ ! -e /etc/sysctl.d/91-tg-web-guard-network.conf ]] || die 'Existing network hardening configuration; inspect manually.'
        warn "New UFW: allow SSH (${ssh_ports[*]}), TCP 80/443; deny other incoming connections."
    fi
fi
if [[ $ssh == y ]]; then
    [[ -x /usr/sbin/sshd && -d /etc/ssh/sshd_config.d ]] && active ssh.service || die 'OpenSSH service required for SSH hardening.'
    [[ $resume == y || ! -e /etc/ssh/sshd_config.d/00-tg-web-guard.conf ]] || die 'SSH hardening configuration already exists.'
fi
if [[ $ban == y ]]; then
    ((${#ssh_ports[@]})) || die 'Cannot identify SSH ports for Fail2Ban.'
    [[ $resume == y || ! -e /etc/fail2ban/jail.d/90-tg-web-guard.local ]] || die 'Fail2Ban configuration already exists.'
fi
if [[ $updates == y && $resume == n && ( -e /etc/apt/apt.conf.d/90-tg-web-guard-periodic || -e /etc/apt/apt.conf.d/99-tg-web-guard-security ) ]]; then
    die 'Existing security update configuration; inspect manually.'
fi
if [[ $ping == y && $resume == n && -e /etc/sysctl.d/90-tg-web-guard-ping.conf ]]; then
    die 'Existing ping configuration; inspect manually.'
fi
if [[ $upgrade == y ]]; then
    printf 'Updating system packages...\n'
    run apt-get upgrade -y --with-new-pkgs --no-remove
    run apt-get check
    ok 'System packages'
    if [[ -e /run/reboot-required ]]; then
        warn 'System updates require a manual reboot.'
    fi
fi
if [[ $resume == n || $resume_clean == y ]]; then
    listeners=$(ss -H -lntu)
    if awk '$5 ~ /:(80|443|2398|8080|8081|8888)$/ {found=1} END {exit !found}' <<<"$listeners"; then
        die 'Required port became occupied after system updates.'
    fi
fi
ensure_packages git openssl nftables build-essential libssl-dev zlib1g-dev
require_commands curl git openssl dig nft make gcc tar sha256sum sha512sum
run apt-get check
held=$(apt-mark showhold)
if [[ -n $held ]]; then warn 'APT package holds are preserved; held packages may not be updated.'; fi
ok 'Dependencies'
if [[ $resume == n || $resume_clean == y ]]; then
    tables=$(nft list tables) || die 'Cannot inspect backend firewall tables.'
    if grep -Fxq 'table inet tproxy_backend' <<<"$tables"; then
        die 'Existing tproxy_backend firewall table; inspect it before installation.'
    fi
fi

if [[ $resume == n ]]; then
    secret=$(openssl rand -hex 16)
    install -d -m 0700 /var/lib/tg-web-guard
    pending_tmp=$(mktemp /var/lib/tg-web-guard/pending.XXXXXXXX)
    printf '%s\n%s\n%s\n' "$domain" "$email" "$secret" >"$pending_tmp"
    mv -T -- "$pending_tmp" "$state"
fi

if [[ $ufw_mode != none ]]; then
    if [[ $ufw_mode == existing ]]; then
        ensure_packages ufw
        require_commands ufw
    else
        rules=$(nft list ruleset) || die 'Cannot inspect nftables after dependency installation.'
        [[ -z $rules ]] || die 'Existing nftables rules detected after dependency installation.'
        if active nftables.service || systemctl is-enabled --quiet nftables.service; then
            die 'nftables.service is active or enabled. Configure the firewall manually.'
        fi
        check_firewall_listeners
        ensure_packages ufw
        require_commands ufw
        grep -Eq '^IPV6=yes$' /etc/default/ufw || die 'UFW IPv6 support is not enabled.'
        mkdir -m 0700 "$work/ufw-before"
        cp -a /etc/ufw "$work/ufw-before/ufw"
        cp -a /etc/default/ufw "$work/ufw-before/default-ufw"
        ufw_backup="$work/ufw-before"
        run ufw default deny incoming
        run ufw default allow outgoing
        for p in "${ssh_ports[@]}"; do run ufw allow "$p/tcp"; done
    fi
    grep -Eq '^IPV6=yes$' /etc/default/ufw || die 'UFW IPv6 support is not enabled.'
    run ufw allow 80/tcp
    run ufw allow 443/tcp
    if [[ $ufw_mode == new ]]; then
        rollback="tg-web-guard-rollback-$$"
        systemd-run --quiet --unit="$rollback" --on-active=3min /usr/sbin/ufw --force disable
        run ufw --force enable
        warn 'Open a second SSH session. Confirm within 3 min or UFW disables.'
        ask 'Second SSH session connected' n || die 'Firewall activation cancelled.'
        systemctl is-active --quiet "$rollback.timer" || die 'Firewall confirmation timed out.'
        systemctl stop "$rollback.timer"
        ufw status | grep '^Status: active$' >/dev/null || die 'Firewall is not active.'
        rollback=''
        ufw_backup=''
    fi
    ok 'Firewall'
    if [[ $ufw_mode == new ]]; then
        network_file=/etc/sysctl.d/91-tg-web-guard-network.conf
        {
            printf '%s\n' 'net.ipv4.tcp_syncookies = 1' \
                'net.ipv4.conf.all.accept_redirects = 0' \
                'net.ipv4.conf.default.accept_redirects = 0' \
                'net.ipv4.conf.all.send_redirects = 0' \
                'net.ipv4.conf.default.send_redirects = 0' \
                'net.ipv4.conf.all.accept_source_route = 0' \
                'net.ipv4.conf.default.accept_source_route = 0'
            if [[ -e /proc/sys/net/ipv6/conf/all/accept_redirects ]]; then
                printf '%s\n' 'net.ipv6.conf.all.accept_redirects = 0' \
                    'net.ipv6.conf.default.accept_redirects = 0' \
                    'net.ipv6.conf.all.accept_source_route = 0' \
                    'net.ipv6.conf.default.accept_source_route = 0'
            fi
        } >"$network_file"
        chmod 0644 "$network_file"
        apply_sysctl "$network_file"
        ok 'Network hardening'
    fi
fi

if [[ $resume == y && $retry_upstream == n ]]; then
    mkdir -m 0755 "$work/site"
    install -m 0644 /srv/tproxy-site/index.html "$work/site/index.html"
    for service in tproxy-firewall.service mtproxy.service tproxy-server.service caddy.service refresh-mtproxy-config.timer; do
        run systemctl enable --now "$service"
    done
else
run git clone --quiet --no-checkout https://github.com/telegramdesktop/tproxy-server.git "$work/upstream"
run git -C "$work/upstream" checkout --quiet --detach "$UPSTREAM"
[[ $(git -C "$work/upstream" rev-parse HEAD) == "$UPSTREAM" ]] || die 'Upstream revision mismatch.'
run python3 -I - "$work/upstream/deploy" <<'PY'
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
patches = [
    (
        "install.sh",
        "apt-get update\napt-get install -y --no-install-recommends ca-certificates curl nftables\n",
        "",
    ),
    (
        "install-mtproxy.sh",
        "apt-get update\napt-get install -y --no-install-recommends ca-certificates curl build-essential iproute2 libssl-dev util-linux zlib1g-dev\n",
        "",
    ),
    (
        "install.sh",
        "caddy_version=2.11.4",
        "caddy_version=2.11.9",
    ),
    (
        "install.sh",
        "caddy_checksum=8220d1f013b6f27510247b2360c9e0ca9f018feebd82515f07635318b34ff9777ccc8fd0b6e6f2486ce3a33fe389fbb7db12d05baa474f4587509fb4f5ebf1c9",
        "caddy_checksum=5b8cb7faf8726a2028ad96a66e54e6e81e8f361bc6175e5d22bbd997cc5177fb",
    ),
    (
        "install.sh",
        "sha512sum \"$caddy_archive\"",
        "sha256sum \"$caddy_archive\"",
    ),
    (
        "install.sh",
        "install -m 0755 \"$caddy_directory/caddy\" /usr/local/bin/caddy",
        "test \"$(\"$caddy_directory/caddy\" version | awk '{print $1}')\" = \"v${caddy_version}\"\nACME_EMAIL=\"$email\" TPROXY_HOSTNAME=\"$hostname\" TPROXY_SITE_ROOT=/srv/tproxy-site \"$caddy_directory/caddy\" adapt --config \"$repository/deploy/Caddyfile\" --adapter caddyfile >/dev/null\ninstall -m 0755 \"$caddy_directory/caddy\" /usr/local/bin/caddy",
    ),
    (
        "install.sh",
        "go_binary=\nif command -v go >/dev/null 2>&1; then\n\tgo_minor=\"$(go env GOVERSION | sed -E 's/^go1\\.([0-9]+).*/\\1/')\"\n\tif [[ \"$go_minor\" =~ ^[0-9]+$ ]] && [[ \"$go_minor\" -ge 20 ]]; then\n\t\tgo_binary=\"$(command -v go)\"\n\tfi\nfi",
        "go_binary=",
    ),
    (
        "install.sh",
        "go_version=1.26.5",
        "go_version=1.26.12",
    ),
    (
        "install.sh",
        "go_checksum=5c2c3b16caefa1d968a94c1daca04a7ca301a496d9b086e17ad77bb81393f053",
        "go_checksum=625e6b3f7170876645a980a9c5813c1bba8b3182ba2d06f002b8dcbb599b9f1f",
    ),
    (
        "install.sh",
        "(cd \"$repository\" && \"$go_binary\" test ./...)",
        "test \"$(\"$go_binary\" env GOVERSION)\" = \"go${go_version}\"\n(cd \"$repository\" && \"$go_binary\" test ./...)",
    ),
    (
        "install.sh",
        "\tif [[ -e \"/opt/go${go_version}\" ]]; then\n\t\trm -rf \"$go_directory/go\"\n\telse\n\t\tmv \"$go_directory/go\" \"/opt/go${go_version}\"\n\tfi",
        "\tmv \"$go_directory/go\" \"$TG_WEB_GUARD_GO_DIR\"",
    ),
    (
        "install.sh",
        "\tgo_binary=\"/opt/go${go_version}/bin/go\"",
        "\tgo_binary=\"$TG_WEB_GUARD_GO_DIR/bin/go\"",
    ),
]
for name, old, new in patches:
    path = root / name
    source = path.read_text()
    if source.count(old) != 1:
        raise SystemExit(f"Unexpected upstream source: {name}")
    path.write_text(source.replace(old, new, 1))
PY
run bash -n "$work/upstream/deploy/install.sh"
run bash -n "$work/upstream/deploy/install-mtproxy.sh"
for pkg in ca-certificates curl nftables build-essential iproute2 libssl-dev util-linux zlib1g-dev; do
    package_installed "$pkg" || die "Upstream dependency missing: $pkg."
done
mkdir -m 0755 "$work/site"
install -m 0644 "$root/index.html" "$work/site/index.html"
if [[ $retry_upstream == y && -f /srv/tproxy-site/index.html ]]; then
    install -m 0644 /srv/tproxy-site/index.html "$work/site/index.html"
fi
printf 'Installing WEB Proxy (this may take a few minutes)...\n'
if ! printf '%s\n' "$secret" | env GOTOOLCHAIN=local TG_WEB_GUARD_GO_DIR="$work/go-toolchain" GOCACHE="$work/go-cache" GOMODCACHE="$work/go-modcache" GOPATH="$work/go-path" bash "$work/upstream/deploy/install.sh" --hostname "$domain" --email "$email" --site-dir "$work/site" --base-path none >"$work/upstream.log" 2>&1; then
    sed -f <(printf 's/%s/[REDACTED]/g\n' "$secret") "$work/upstream.log" >>"$log"
    die 'Upstream installation failed. Inspect the diagnostic log and retry with --resume.'
fi
pending_tmp=$(mktemp /var/lib/tg-web-guard/pending.XXXXXXXX)
printf '%s\n' "$domain" >"$pending_tmp"
mv -T -- "$pending_tmp" "$state"
fi
ok 'WEB Proxy'

if [[ $ping == y ]]; then
    file=/etc/sysctl.d/90-tg-web-guard-ping.conf
    printf 'net.ipv4.icmp_echo_ignore_all = 1\n' >"$file"
    if [[ -e /proc/sys/net/ipv6/icmp/echo_ignore_all ]]; then printf 'net.ipv6.icmp.echo_ignore_all = 1\n' >>"$file"; fi
    chmod 0644 "$file"
    apply_sysctl "$file"
    if [[ -e /proc/sys/net/ipv6/conf/all/disable_ipv6 && $(sysctl -n net.ipv6.conf.all.disable_ipv6) == 0 && ! -e /proc/sys/net/ipv6/icmp/echo_ignore_all ]]; then
        warn 'This kernel does not expose the IPv6 echo setting; only IPv4 ping was blocked.'
    fi
    ok 'Ping settings applied'
fi
if [[ $ban == y ]]; then
    existing_jail=n
    if command -v fail2ban-client >/dev/null && fail2ban-client status sshd >/dev/null 2>&1; then existing_jail=y; fi
    ensure_packages fail2ban python3-systemd iptables
    require_commands fail2ban-client
    if [[ $existing_jail == n && ! -e /etc/fail2ban/jail.d/90-tg-web-guard.local ]]; then
        ports=$(IFS=,; printf '%s' "${ssh_ports[*]}")
        cat >/etc/fail2ban/jail.d/90-tg-web-guard.local <<JAIL
[sshd]
enabled = true
backend = systemd
port = $ports
maxretry = 5
findtime = 10m
bantime = 1h
JAIL
        if ! fail2ban-client -t >"$work/command.log" 2>&1; then
            rm -f /etc/fail2ban/jail.d/90-tg-web-guard.local
            die 'Fail2Ban configuration rejected; change removed.'
        fi
    elif [[ $existing_jail == y ]]; then
        warn 'Existing SSH jail preserved.'
    fi
    run systemctl enable --now fail2ban.service
    if [[ $existing_jail == n ]]; then
        run fail2ban-client -t
        run fail2ban-client reload
    fi
    run fail2ban-client status sshd
    ok 'Fail2Ban'
fi
if [[ $ssh == y ]]; then
    file=/etc/ssh/sshd_config.d/00-tg-web-guard.conf
    new_ssh_file=n
    if [[ -e $file ]]; then
        cmp -s "$file" <(printf 'MaxAuthTries 4\nLoginGraceTime 45\nPermitEmptyPasswords no\n') || die 'Existing SSH hardening file differs; inspect it manually.'
    else
        new_ssh_file=y
        printf 'MaxAuthTries 4\nLoginGraceTime 45\nPermitEmptyPasswords no\n' >"$file"
    fi
    chmod 0644 "$file"
    effective=$(/usr/sbin/sshd -T 2>/dev/null) || effective=''
    if ! /usr/sbin/sshd -t || ! grep -Fxq 'maxauthtries 4' <<<"$effective" || ! grep -Fxq 'logingracetime 45' <<<"$effective" || ! grep -Fxq 'permitemptypasswords no' <<<"$effective" || ! systemctl reload ssh.service; then
        if [[ $new_ssh_file == y ]]; then
            rm -f "$file"
            systemctl reload ssh.service || true
            die 'SSH configuration rejected; change removed.'
        fi
        die 'Existing SSH hardening configuration could not be verified; inspect manually.'
    fi
    ok 'SSH hardening (authentication methods unchanged)'
fi
if [[ $updates == y ]]; then
    ensure_packages unattended-upgrades
    require_commands unattended-upgrade
    printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' >/etc/apt/apt.conf.d/90-tg-web-guard-periodic
    cat >/etc/apt/apt.conf.d/99-tg-web-guard-security <<'APT'
#clear Unattended-Upgrade::Allowed-Origins;
#clear Unattended-Upgrade::Origins-Pattern;
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Remove-Unused-Dependencies "false";
Unattended-Upgrade::Remove-New-Unused-Dependencies "false";
Unattended-Upgrade::Remove-Unused-Kernel-Packages "false";
APT
    if [[ $ID == ubuntu ]]; then
        printf '%s\n' 'Unattended-Upgrade::Allowed-Origins { "${distro_id}:${distro_codename}-security"; };' >>/etc/apt/apt.conf.d/99-tg-web-guard-security
    else
        printf '%s\n' 'Unattended-Upgrade::Origins-Pattern { "origin=Debian,codename=${distro_codename}-security,label=Debian-Security"; "origin=Debian,codename=${distro_codename},label=Debian-Security"; };' >>/etc/apt/apt.conf.d/99-tg-web-guard-security
    fi
fi

if [[ $tidy == y ]]; then
    printf 'Cleaning up system...\n'
    cleanup_ok=y
    cleanup_apt=(apt-get -o DPkg::Lock::Timeout=120 -o APT::Get::Remove=true -o APT::Get::Assume-No=false -o APT::Get::Purge=false -o APT::Get::AutomaticRemove=false)
    if "${cleanup_apt[@]}" -s autoremove >"$work/autoremove.plan" 2>&1; then
        protected=n
        candidates=()
        while read -r action pkg _; do
            case $action in
                Inst|Conf|Purg) protected=y; break;;
                Remv) ;;
                *) continue;;
            esac
            [[ $pkg =~ ^[a-z0-9][a-z0-9+.-]*(:[a-z0-9-]+)?$ ]] || { protected=y; break; }
            candidates+=("$pkg")
            pkg=${pkg%%:*}
            if [[ -v checked_packages[$pkg] ]]; then protected=y; break; fi
            case $pkg in
                linux-*|openssh-*|systemd*|libsystemd*|udev|libudev*|libc6*|libssl*|libgcc*|libstdc++*|libpam*|libnss*|libcap*|zlib*|bash|apt|dpkg|ca-certificates|curl|tar|gzip|util-linux|nftables|iptables|ufw|fail2ban|unattended-upgrades)
                    protected=y; break;;
            esac
        done <"$work/autoremove.plan"
        if [[ $protected == y ]]; then
            warn 'Protected packages in cleanup plan. Skipping package removal.'
            cleanup_ok=n
        elif ((${#candidates[@]})); then
            : >"$work/removal.expected"
            for pkg in "${candidates[@]}"; do
                record=$(dpkg-query -W -f='${Package} ${Version} ${Architecture}\n' "$pkg" 2>/dev/null) || { protected=y; break; }
                if [[ -z $record || $record == *$'\n'* ]]; then protected=y; break; fi
                printf '%s\n' "$record" >>"$work/removal.expected"
            done
            if [[ $protected == y ]]; then
                warn 'Cannot verify package identities. Skipping package removal.'
                cleanup_ok=n
            else
                cat >"$work/removal-guard" <<'PY'
#!/usr/bin/python3 -I
from collections import Counter
from pathlib import Path
import sys

def abort():
    raise SystemExit("APT removal plan changed; refusing package changes.")

lines = sys.stdin.read().splitlines()
if not lines or lines[0] != "VERSION 3":
    abort()
try:
    start = lines.index("", 1) + 1
except ValueError:
    abort()
expected = Counter(Path(__file__).with_name("removal.expected").read_text().splitlines())
actual = Counter()
for line in lines[start:]:
    fields = line.split()
    if len(fields) != 9 or fields[-1] != "**REMOVE**" or fields[5] != "-":
        abort()
    name = fields[0].split(":", 1)[0]
    actual[f"{name} {fields[1]} {fields[2]}"] += 1
if not expected or actual != expected:
    abort()
PY
                chmod 0700 "$work/removal-guard"
                printf 'Removing unused packages: %s\n' "${candidates[*]}"
                if ! "${cleanup_apt[@]}" \
                    -o "DPkg::Pre-Install-Pkgs::=$work/removal-guard" \
                    -o "DPkg::Tools::Options::$work/removal-guard::Version=3" \
                    -y autoremove >"$work/command.log" 2>&1; then
                    cat "$work/command.log" >>"$log"
                    warn 'Package removal cancelled or failed. Continuing with cache cleanup.'
                    cleanup_ok=n
                fi
            fi
        fi
    else
        warn 'Could not verify unused packages. Skipping package removal.'
        cleanup_ok=n
    fi
    if ! apt-get -o DPkg::Lock::Timeout=120 clean >"$work/command.log" 2>&1; then
        warn 'APT cache cleanup failed.'
        cleanup_ok=n
    fi
    if [[ $cleanup_ok == y ]]; then ok 'System cleanup'; else warn 'System cleanup partially completed.'; fi
fi

if [[ $updates == y ]]; then
    run systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
    for timer in apt-daily.timer apt-daily-upgrade.timer; do
        active "$timer" && systemctl is-enabled --quiet "$timer" || die "$timer is not enabled and active."
    done
    ok 'Security updates'
fi

ready=n
for ((i=0;i<20;i++)); do
    if curl --noproxy '*' -fsS --max-time 5 http://127.0.0.1:8081/readyz >/dev/null 2>&1; then ready=y; break; fi
    sleep 1
done
[[ $ready == y ]] || die 'Proxy readiness check failed; inspect tproxy-server and mtproxy logs.'
ready=n
for ((i=0;i<30;i++)); do
    if curl --noproxy '*' -fsS --max-time 5 --resolve "$domain:443:127.0.0.1" "https://$domain/" -o "$work/site-response" 2>/dev/null; then ready=y; break; fi
    sleep 3
done
[[ $ready == y ]] || die 'HTTPS verification failed; check DNS, provider firewall and Caddy logs.'
cmp -s "$work/site/index.html" "$work/site-response" || die 'Landing page response differs from index.html.'
for service in tproxy-firewall.service mtproxy.service tproxy-server.service caddy.service refresh-mtproxy-config.timer; do
    active "$service" || die "$service is not active."
    systemctl is-enabled --quiet "$service" || die "$service is not enabled at boot."
done
if [[ $ufw_mode != none ]]; then
    ufw status | grep '^Status: active$' >/dev/null || die 'Firewall is no longer active.'
fi
if [[ $ban == y ]]; then active fail2ban.service && systemctl is-enabled --quiet fail2ban.service || die 'Fail2Ban is not enabled and active.'; fi
ok 'TLS certificate'
ok 'Landing page'
nft -n list chain inet tproxy_backend local_backend >"$work/backend.rules" || die 'Backend firewall rule missing.'
grep -Eq 'iifname != "lo" tcp dport \{ 2398, 8888 \} drop' "$work/backend.rules" || die 'Backend firewall rule not verified.'
[[ $(stat -c '%u:%a' /etc/tproxy-server/profiles.json) == 0:400 ]] || die 'Unexpected proxy credential file permissions.'
[[ $(stat -c '%u:%a' /etc/mtproxy/mtproxy.env) == 0:640 ]] || die 'Unexpected MTProxy credential file permissions.'
ok 'Secret file permissions'
if [[ $ufw_mode == new ]]; then verify_sysctl "$network_file"; fi
if [[ $ping == y ]]; then verify_sysctl /etc/sysctl.d/90-tg-web-guard-ping.conf; fi
ok 'Service checks'
warn 'Local checks passed. Test Telegram from another network.'
rm -f -- "$state"
printf '\n%sInstallation complete.%s\nDomain: %s\nPort: 443\n\nProxy link:\nhttps://t.me/webproxy?server=%s&secret=%s\n' "$green" "$reset" "$domain" "$domain" "$secret"
printf '\nUse a WEB Proxy-compatible Telegram client. Keep the link private.\n'
