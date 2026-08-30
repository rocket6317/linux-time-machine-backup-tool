#!/usr/bin/env bash
set -Eeuo pipefail

[[ $EUID -eq 0 ]] || { printf 'Run this uninstaller as root.\n' >&2; exit 1; }

systemctl disable --now restic-linux-backup.timer restic-linux-backup-check.timer 2>/dev/null || true
systemctl stop restic-linux-backup.service restic-linux-backup-check.service 2>/dev/null || true

for target in \
    /usr/sbin/restic-linux-backup \
    /etc/systemd/system/restic-linux-backup.service \
    /etc/systemd/system/restic-linux-backup.timer \
    /etc/systemd/system/restic-linux-backup-check.service \
    /etc/systemd/system/restic-linux-backup-check.timer \
    /etc/logrotate.d/restic-linux-backup \
    /usr/share/doc/restic-linux-backup/README.md \
    /usr/share/doc/restic-linux-backup/LICENSE \
    /usr/share/doc/restic-linux-backup/CHANGELOG.md \
    /usr/share/doc/restic-linux-backup/configuration.md \
    /usr/share/doc/restic-linux-backup/architecture.md; do
    if [[ -e "$target" || -L "$target" ]]; then
        unlink -- "$target"
        printf 'Removed %s\n' "$target"
    fi
done

rmdir /usr/share/doc/restic-linux-backup 2>/dev/null || true

systemctl daemon-reload
printf 'Configuration, credentials, state, logs, and repository data were preserved.\n'
printf 'Remove them manually only after confirming they are no longer needed.\n'
