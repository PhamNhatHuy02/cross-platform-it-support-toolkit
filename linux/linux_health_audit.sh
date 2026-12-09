#!/usr/bin/env bash

set -u

RETENTION_DAYS=30
CLEANUP_LOGS=0

usage() {
    cat <<'USAGE'
Usage: linux_health_audit.sh [options]

Options:
  --cleanup-logs             Preview and remove eligible old rotated logs after confirmation
  --retention-days N         Retention period in days (default: 30)
  --help                     Show this help
USAGE
}

parse_args() {
    while (($# > 0)); do
        case "$1" in
            --cleanup-logs)
                CLEANUP_LOGS=1
                ;;
            --retention-days)
                if [[ -z "${2:-}" || ! "${2}" =~ ^[1-9][0-9]*$ ]]; then
                    printf '%s\n' "--retention-days requires a positive integer." >&2
                    exit 2
                fi
                RETENTION_DAYS="$2"
                shift
                ;;
            --help|-h)
                usage
                exit 0
                ;;
            *)
                printf 'Unknown option: %s\n\n' "$1" >&2
                usage >&2
                exit 2
                ;;
        esac
        shift
    done
}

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

journal_available() {
    command -v journalctl >/dev/null 2>&1 &&
        journalctl --no-pager -n 1 >/dev/null 2>&1
}

list_rotated_logs() {
    [[ -d /var/log ]] || return 0

    find /var/log -xdev -type f \( \
        -name '*.gz' -o -name '*.old' -o -name '*.1' -o -name '*.2' -o -name '*.3' \
    \) -mtime "+$RETENTION_DAYS" -print 2>/dev/null
}

confirm_cleanup() {
    local answer
    printf '%s' "Type YES to remove the listed old rotated logs: "
    read -r answer
    [[ "$answer" == "YES" ]]
}

maintain_logs() {
    print_header "Log maintenance"
    printf 'Retention: %s days\n' "$RETENTION_DAYS"

    local logrotate_ready=0
    if command -v logrotate >/dev/null 2>&1 && [[ -f /etc/logrotate.conf ]]; then
        logrotate_ready=1
        printf '%s\n' "logrotate policy found: /etc/logrotate.conf"
    else
        printf '%s\n' "logrotate policy is unavailable; journal and rotated-file checks will continue."
    fi

    if journal_available; then
        journalctl --disk-usage --no-pager 2>/dev/null || true
    else
        printf '%s\n' "systemd journal is unavailable or unreadable."
    fi

    local rotated_logs=()
    mapfile -t rotated_logs < <(list_rotated_logs)

    if ((${#rotated_logs[@]} == 0)); then
        printf '%s\n' "No eligible rotated log files found."
    else
        printf '\nEligible rotated log files:\n'
        printf '  %s\n' "${rotated_logs[@]}"
    fi

    if ((CLEANUP_LOGS == 0)); then
        printf '\nAudit mode: no log files were changed.\n'
        printf '%s\n' "Use --cleanup-logs to preview and confirm cleanup."
        return
    fi

    if ((${#rotated_logs[@]} == 0)) && ! journal_available; then
        printf '%s\n' "Nothing to clean."
        return
    fi

    if ! confirm_cleanup; then
        printf '%s\n' "Log cleanup cancelled."
        return
    fi

    if ((logrotate_ready == 1)); then
        if ((EUID == 0)); then
            logrotate /etc/logrotate.conf || true
        elif command -v sudo >/dev/null 2>&1; then
            sudo logrotate /etc/logrotate.conf || true
        else
            printf '%s\n' "Cannot apply logrotate without root or sudo."
        fi
    fi

    if journal_available; then
        if ((EUID == 0)); then
            journalctl --vacuum-time="${RETENTION_DAYS}d" --no-pager || true
        elif command -v sudo >/dev/null 2>&1; then
            sudo journalctl --vacuum-time="${RETENTION_DAYS}d" --no-pager || true
        else
            printf '%s\n' "Cannot clean the journal without root or sudo."
        fi
    fi

    if ((${#rotated_logs[@]} > 0)); then
        if ((EUID == 0)); then
            rm -f -- "${rotated_logs[@]}"
        elif command -v sudo >/dev/null 2>&1; then
            sudo rm -f -- "${rotated_logs[@]}"
        else
            printf '%s\n' "Cannot remove rotated logs without root or sudo."
        fi
    fi

    printf '%s\n' "Log cleanup command completed. Run the audit again to review the remaining usage."
}

main() {
    parse_args "$@"
    printf 'Linux health audit | %s\n' "$(date --iso-8601=seconds)"
    check_filesystems
    check_services
    check_failed_logins
    maintain_logs
}

main "$@"
