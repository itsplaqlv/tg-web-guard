#!/usr/bin/env bash
bootstrap() (
    set -Eeuo pipefail
    umask 077
    if [[ $EUID -ne 0 ]]; then
        printf '[ERROR] Run as root.\n' >&2
        exit 1
    fi
    if [[ ! -d /run/systemd/system ]] || ! ( : </dev/tty ) 2>/dev/null; then
        printf '[ERROR] An interactive systemd host is required.\n' >&2
        exit 1
    fi
    [[ $# -eq 0 || ( $# -eq 1 && $1 == --resume ) ]] || { printf '[ERROR] Invalid argument.\n' >&2; exit 1; }
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    if ! curl -fsSL --connect-timeout 15 --max-time 180 --retry 2 --proto '=https' --proto-redir '=https' \
        https://github.com/itsplaqlv/tg-web-guard/archive/refs/heads/main.tar.gz \
        -o "$work/source.tar.gz"; then
        printf '[ERROR] Could not download TG WEB GUARD.\n' >&2
        exit 1
    fi
    tar -xzf "$work/source.tar.gz" -C "$work" --no-same-owner --no-same-permissions
    source_dir="$work/tg-web-guard-main"
    if [[ ! -f $source_dir/install.sh || ! -f $source_dir/index.html ]]; then
        printf '[ERROR] Installation files are missing.\n' >&2
        exit 1
    fi
    if ! bash -n "$source_dir/install.sh"; then
        printf '[ERROR] Installer syntax check failed.\n' >&2
        exit 1
    fi
    bash "$source_dir/install.sh" "$@" </dev/tty
)
bootstrap "$@"
