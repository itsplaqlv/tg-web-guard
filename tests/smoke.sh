#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
bash -n install.sh
bash -n bootstrap.sh

source <(sed '/^printf .*TG WEB GUARD/,$d' install.sh)
domain=proxy.example.test
scenario=ok
curl() {
    case $scenario in
        no_ip) printf '%s\n' 203.0.113.10; return 1;;
        fallback) if [[ $* == *api.ipify.org* ]]; then return 1; fi;;
    esac
    printf '%s\n' 203.0.113.10
}
dig() {
    local type='A' status=NOERROR
    for arg in "$@"; do [[ $arg != AAAA ]] || type=AAAA; done
    if [[ $scenario == nxdomain ]]; then status=NXDOMAIN; fi
    if [[ $scenario == servfail || ( $scenario == aaaa_fail && $type == AAAA ) ]]; then status=SERVFAIL; fi
    printf ';; ->>HEADER<<- opcode: QUERY, status: %s, id: 1\n' "$status"
    if [[ $type == A ]]; then
        case $scenario in
            mismatch) printf '%s 300 IN A 203.0.113.20\n' "$domain";;
            missing|nxdomain|servfail) ;;
            multiple) printf '%s 300 IN A 203.0.113.10\n%s 300 IN A 203.0.113.20\n' "$domain" "$domain";;
            *) printf '%s 300 IN A 203.0.113.10\n' "$domain";;
        esac
    elif [[ $scenario == ipv6 || $scenario == ipv6_bad ]]; then
        if [[ $scenario == ipv6 ]]; then
            printf '%s 300 IN AAAA 2001:0db8:0:0:0:0:0:1\n' "$domain"
        else
            printf '%s 300 IN AAAA 2001:db8::2\n' "$domain"
        fi
    fi
}
ip() { printf '2: eth0 inet6 2001:db8::1/64 scope global\n'; }
check_dns
for scenario in mismatch missing nxdomain ipv6_bad servfail aaaa_fail multiple no_ip; do
    if check_dns; then printf 'Unexpected DNS success: %s\n' "$scenario" >&2; exit 1; fi
done
for scenario in ipv6 fallback; do check_dns; done

package_installed() { [[ $1 == present || ( $1 == missing && $installed == y ) ]]; }
installed=n
calls=()
run() {
    calls+=("$*")
    if [[ $* == *'install -y'* ]]; then installed=y; fi
}
ensure_packages present
[[ ${#calls[@]} == 0 ]]
ensure_packages present missing
[[ ${#calls[@]} == 2 && ${calls[0]} == *'update' && ${calls[1]} == *'missing' && ${calls[1]} != *'present'* ]]
ensure_packages missing
[[ ${#calls[@]} == 2 ]]
printf 'Smoke tests passed.\n'
