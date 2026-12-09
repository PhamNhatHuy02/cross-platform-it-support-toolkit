#!/usr/bin/env bash

set -u

print_header() {
    printf '\n== %s ==\n' "$1"
}

check_filesystems() {
    print_header "Filesystem usage"
    df -hP -x squashfs -x tmpfs -x devtmpfs 2>/dev/null || df -hP
}

check_services() {
    print_header "Services"
    if ! command -v systemctl >/dev/null 2>&1; then
        printf '%s\n' "systemctl is not installed; service check skipped."
        return
    fi

    if ! systemctl list-units --type=service --no-pager >/dev/null 2>&1; then
        printf '%s\n' "systemd is not running in this WSL instance; service check skipped."
        return
    fi

    systemctl --no-pager --type=service --state=running
    printf '\nFailed services:\n'
    systemctl --failed --no-pager --type=service || true
}

check_failed_logins() {
    print_header "Failed login indicators (recent log data)"

    if command -v journalctl >/dev/null 2>&1 && journalctl --no-pager -n 1 >/dev/null 2>&1; then
        journalctl --no-pager --since "7 days ago" 2>/dev/null |
            grep -Ei 'failed password|authentication failure|failed login' ||
            printf '%s\n' "No matching failed-login entries found in the last 7 days."
        return
    fi

    if [[ -r /var/log/auth.log ]]; then
        grep -Ei 'failed password|authentication failure|failed login' /var/log/auth.log ||
            printf '%s\n' "No matching entries found in /var/log/auth.log."
        return
    fi

    printf '%s\n' "No readable journal or authentication log was found."
}

main() {
    printf 'Linux health audit | %s\n' "$(date --iso-8601=seconds)"
    check_filesystems
    check_services
    check_failed_logins
}

main "$@"
