#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

[[ $EUID -eq 0 ]] || { printf 'Run this installer as root.\n' >&2; exit 1; }

SOURCE_DIR="$(cd -- "$(dirname -- "$0")" && pwd -P)"
readonly SOURCE_DIR
readonly PREFIX="${PREFIX:-/usr}"
readonly SYSCONFDIR="${SYSCONFDIR:-/etc}"
readonly SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"
readonly DEST_CONFIG="$SYSCONFDIR/restic-linux-backup"
BACKUP_DIR="/root/restic-linux-backup-install-backups/$(date +%Y%m%dT%H%M%S%z)"
readonly BACKUP_DIR

backup_existing() {
    local target="$1" relative
    [[ -e "$target" || -L "$target" ]] || return 0
    relative="${target#/}"
    install -d -m 0700 "$BACKUP_DIR/$(dirname -- "$relative")"
    cp -a -- "$target" "$BACKUP_DIR/$relative"
}

install_managed() {
    local source="$1" target="$2" mode="$3"
    backup_existing "$target"
    install -D -o root -g root -m "$mode" "$source" "$target"
}

for command in restic jq curl gzip flock numfmt sha256sum systemctl systemd-analyze; do
    command -v "$command" >/dev/null || {
        printf 'Missing required command: %s\n' "$command" >&2
        exit 1
    }
done

bash -n "$SOURCE_DIR/bin/restic-linux-backup"
install -d -o root -g root -m 0700 "$BACKUP_DIR" "$DEST_CONFIG" "$DEST_CONFIG/hooks.d"
install_managed "$SOURCE_DIR/bin/restic-linux-backup" "$PREFIX/sbin/restic-linux-backup" 0700
install_managed "$SOURCE_DIR/systemd/restic-linux-backup.service" "$SYSTEMD_DIR/restic-linux-backup.service" 0644
install_managed "$SOURCE_DIR/systemd/restic-linux-backup.timer" "$SYSTEMD_DIR/restic-linux-backup.timer" 0644
install_managed "$SOURCE_DIR/systemd/restic-linux-backup-check.service" "$SYSTEMD_DIR/restic-linux-backup-check.service" 0644
install_managed "$SOURCE_DIR/systemd/restic-linux-backup-check.timer" "$SYSTEMD_DIR/restic-linux-backup-check.timer" 0644
install_managed "$SOURCE_DIR/config/restic-linux-backup.logrotate" "$SYSCONFDIR/logrotate.d/restic-linux-backup" 0644
install_managed "$SOURCE_DIR/README.md" "$PREFIX/share/doc/restic-linux-backup/README.md" 0644
install_managed "$SOURCE_DIR/LICENSE" "$PREFIX/share/doc/restic-linux-backup/LICENSE" 0644
install_managed "$SOURCE_DIR/CHANGELOG.md" "$PREFIX/share/doc/restic-linux-backup/CHANGELOG.md" 0644
install_managed "$SOURCE_DIR/docs/configuration.md" "$PREFIX/share/doc/restic-linux-backup/configuration.md" 0644
install_managed "$SOURCE_DIR/docs/architecture.md" "$PREFIX/share/doc/restic-linux-backup/architecture.md" 0644

# Configuration is never overwritten during upgrades.
[[ -e "$DEST_CONFIG/config" ]] || install -o root -g root -m 0600 "$SOURCE_DIR/config/config.example" "$DEST_CONFIG/config"
[[ -e "$DEST_CONFIG/paths" ]] || install -o root -g root -m 0600 "$SOURCE_DIR/config/paths.example" "$DEST_CONFIG/paths"
[[ -e "$DEST_CONFIG/excludes" ]] || install -o root -g root -m 0600 "$SOURCE_DIR/config/excludes.example" "$DEST_CONFIG/excludes"
install -o root -g root -m 0600 "$SOURCE_DIR/config/ntfy.env.example" "$DEST_CONFIG/ntfy.env.example"
install -o root -g root -m 0600 "$SOURCE_DIR/examples/hooks.d/10-postgresql-docker.example" "$DEST_CONFIG/hooks.d/10-postgresql-docker.example"
install -o root -g root -m 0600 "$SOURCE_DIR/examples/hooks.d/20-mariadb-docker.example" "$DEST_CONFIG/hooks.d/20-mariadb-docker.example"

systemd-analyze verify "$SYSTEMD_DIR"/restic-linux-backup*.service "$SYSTEMD_DIR"/restic-linux-backup*.timer
systemctl daemon-reload

printf 'Installed restic-linux-backup. Existing configuration was preserved.\n'
printf 'Next: edit %s/config, paths, excludes, and hooks.d; then run preflight.\n' "$DEST_CONFIG"
printf 'Timers are intentionally not enabled by the installer.\n'
printf 'Backups of replaced managed files: %s\n' "$BACKUP_DIR"
