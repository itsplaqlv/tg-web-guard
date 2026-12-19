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
    archive_ref=refs/tags/v1.0
    dev=n
    resume=n
    installer_args=()
    for arg in "$@"; do
        case "$arg" in
            --dev)
                if [[ $dev == y ]]; then
                    printf '[ERROR] Duplicate argument: --dev.\n' >&2
                    exit 1
                fi
                dev=y
                archive_ref=refs/heads/dev
                ;;
            --resume)
                if [[ $resume == y ]]; then
                    printf '[ERROR] Duplicate argument: --resume.\n' >&2
                    exit 1
                fi
                resume=y
                installer_args+=(--resume)
                ;;
            *)
                printf '[ERROR] Invalid argument: %s.\n' "$arg" >&2
                exit 1
                ;;
        esac
    done
    if ! command -v tar >/dev/null || ! command -v gzip >/dev/null || ! command -v flock >/dev/null; then
        printf 'Installing bootstrap dependencies...\n'
        apt-get -o Acquire::Retries=3 -o APT::Update::Error-Mode=any update
        DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove --no-install-recommends tar gzip util-linux
    fi
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    if ! curl -fsSL --connect-timeout 15 --max-time 180 --retry 2 --proto '=https' --proto-redir '=https' \
        "https://github.com/itsplaqlv/tg-web-guard/archive/${archive_ref}.tar.gz" \
        -o "$work/source.tar.gz"; then
        printf '[ERROR] Could not download TG WEB GUARD.\n' >&2
        exit 1
    fi
    source_dir="$work/source"
    mkdir -m 0700 "$source_dir"
    tar -xzf "$work/source.tar.gz" -C "$source_dir" --strip-components=1 --no-same-owner --no-same-permissions
    if [[ ! -f $source_dir/install.sh || ! -f $source_dir/index.html ]]; then
        printf '[ERROR] Installation files are missing.\n' >&2
        exit 1
    fi
    if ! bash -n "$source_dir/install.sh"; then
        printf '[ERROR] Installer syntax check failed.\n' >&2
        exit 1
    fi
    bash "$source_dir/install.sh" "${installer_args[@]}" </dev/tty
)
bootstrap "$@"
