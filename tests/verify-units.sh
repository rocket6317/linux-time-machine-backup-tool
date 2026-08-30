#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
readonly PROJECT_DIR
TEST_DIR="$(mktemp -d)"
readonly TEST_DIR
trap 'rm -rf -- "$TEST_DIR"' EXIT

for unit in "$PROJECT_DIR"/systemd/*; do
    sed 's#/usr/sbin/restic-linux-backup#/usr/bin/true#g' "$unit" >"$TEST_DIR/$(basename "$unit")"
done

systemd-analyze verify "$TEST_DIR"/*.service "$TEST_DIR"/*.timer
