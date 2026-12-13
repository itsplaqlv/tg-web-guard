#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/.."
bash -n install.sh bootstrap.sh
bash -n bootstrap.sh

# Load only installer helpers; never execute the root-level installation.
source <(sed '/^printf .*TG WEB GUARD/,$d' install.sh)
domain=proxy.example.test
scenario=ok
curl() { printf '%s\n' 203.0.113.10; }
dig() {
    local type='A' status=NOERROR
    for arg in "$@"; do [[ $arg != AAAA ]] || type=AAAA; done
    if [[ $scenario == nxdomain ]]; then status=NXDOMAIN; fi
    printf ';; ->>HEADER<<- opcode: QUERY, status: %s, id: 1\n' "$status"
    if [[ $type == A ]]; then
        case $scenario in
            mismatch) printf '%s 300 IN A 203.0.113.20\n' "$domain";;
            missing|nxdomain) ;;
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
for scenario in mismatch missing nxdomain ipv6_bad; do
    if check_dns; then printf 'Unexpected DNS success: %s\n' "$scenario" >&2; exit 1; fi
done
scenario=ipv6
check_dns

# Mock package state and apt calls; test that only missing packages are installed.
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
