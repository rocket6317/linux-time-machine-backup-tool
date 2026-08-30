#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
readonly PROJECT_DIR
VERSION="$(tr -d '\n' <"$PROJECT_DIR/VERSION")"
readonly VERSION
readonly ARCH="${ARCH:-all}"
BUILD_DIR="$(mktemp -d)"
readonly BUILD_DIR
trap 'rm -rf -- "$BUILD_DIR"' EXIT
chmod 0755 "$BUILD_DIR"

command -v dpkg-deb >/dev/null || { printf 'dpkg-deb is required.\n' >&2; exit 1; }

install -d -m 0755 \
    "$BUILD_DIR/DEBIAN" \
    "$BUILD_DIR/usr/sbin" \
    "$BUILD_DIR/usr/share/doc/restic-linux-backup" \
    "$BUILD_DIR/lib/systemd/system" \
    "$BUILD_DIR/etc/logrotate.d"
install -d -m 0700 "$BUILD_DIR/etc/restic-linux-backup" "$BUILD_DIR/etc/restic-linux-backup/hooks.d"
chmod 0755 \
    "$BUILD_DIR/etc" \
    "$BUILD_DIR/lib" \
    "$BUILD_DIR/lib/systemd" \
    "$BUILD_DIR/usr" \
    "$BUILD_DIR/usr/share" \
    "$BUILD_DIR/usr/share/doc"

install -m 0700 "$PROJECT_DIR/bin/restic-linux-backup" "$BUILD_DIR/usr/sbin/restic-linux-backup"
install -m 0600 "$PROJECT_DIR/config/config.example" "$BUILD_DIR/etc/restic-linux-backup/config"
install -m 0600 "$PROJECT_DIR/config/paths.example" "$BUILD_DIR/etc/restic-linux-backup/paths"
install -m 0600 "$PROJECT_DIR/config/excludes.example" "$BUILD_DIR/etc/restic-linux-backup/excludes"
install -m 0600 "$PROJECT_DIR/config/ntfy.env.example" "$BUILD_DIR/etc/restic-linux-backup/ntfy.env.example"
install -m 0600 "$PROJECT_DIR/examples/hooks.d/10-postgresql-docker.example" "$BUILD_DIR/etc/restic-linux-backup/hooks.d/10-postgresql-docker.example"
install -m 0600 "$PROJECT_DIR/examples/hooks.d/20-mariadb-docker.example" "$BUILD_DIR/etc/restic-linux-backup/hooks.d/20-mariadb-docker.example"
install -m 0644 "$PROJECT_DIR"/systemd/* "$BUILD_DIR/lib/systemd/system/"
install -m 0644 "$PROJECT_DIR/config/restic-linux-backup.logrotate" "$BUILD_DIR/etc/logrotate.d/restic-linux-backup"
install -m 0644 "$PROJECT_DIR/README.md" "$PROJECT_DIR/LICENSE" "$PROJECT_DIR/CHANGELOG.md" "$BUILD_DIR/usr/share/doc/restic-linux-backup/"
install -m 0644 "$PROJECT_DIR/docs/configuration.md" "$PROJECT_DIR/docs/architecture.md" "$BUILD_DIR/usr/share/doc/restic-linux-backup/"

cat >"$BUILD_DIR/DEBIAN/control" <<EOF
Package: restic-linux-backup
Version: $VERSION
Section: admin
Priority: optional
Architecture: $ARCH
Depends: bash, restic, jq, curl, gzip, coreutils, findutils, util-linux, systemd
Recommends: rclone
Suggests: docker.io
Maintainer: rocket6317 <rocket6317@users.noreply.github.com>
Description: Encrypted, versioned Linux system backups with restic
 A conservative systemd backup runner with retention, hook-based database
 dumps, bounded integrity checking, restore verification, and ntfy support.
EOF

cat >"$BUILD_DIR/DEBIAN/conffiles" <<'EOF'
/etc/restic-linux-backup/config
/etc/restic-linux-backup/paths
/etc/restic-linux-backup/excludes
/etc/logrotate.d/restic-linux-backup
EOF

cat >"$BUILD_DIR/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
systemctl daemon-reload >/dev/null 2>&1 || true
echo 'Edit /etc/restic-linux-backup/config, paths, excludes, and hooks.d.'
echo 'Timers remain disabled until explicitly enabled by the administrator.'
EOF

cat >"$BUILD_DIR/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
    systemctl disable --now restic-linux-backup.timer restic-linux-backup-check.timer >/dev/null 2>&1 || true
fi
EOF

cat >"$BUILD_DIR/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
systemctl daemon-reload >/dev/null 2>&1 || true
EOF

chmod 0755 "$BUILD_DIR/DEBIAN/postinst" "$BUILD_DIR/DEBIAN/prerm" "$BUILD_DIR/DEBIAN/postrm"
(cd "$BUILD_DIR" && find etc lib usr -type f -print0 | sort -z | xargs -0 md5sum) >"$BUILD_DIR/DEBIAN/md5sums"
dpkg-deb --root-owner-group --build "$BUILD_DIR" "$PROJECT_DIR/restic-linux-backup_${VERSION}_${ARCH}.deb"
