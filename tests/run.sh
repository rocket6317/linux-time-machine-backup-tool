#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
readonly PROJECT_DIR
TEST_DIR="$(mktemp -d)"
readonly TEST_DIR
trap 'rm -rf -- "$TEST_DIR"' EXIT

passed=0
failed=0

pass() { printf 'ok - %s\n' "$1"; ((passed += 1)); }
fail() { printf 'not ok - %s\n' "$1" >&2; ((failed += 1)); }

assert_eq() {
    local expected="$1" actual="$2" description="$3"
    if [[ "$expected" == "$actual" ]]; then pass "$description"; else
        printf '  expected: %s\n  actual:   %s\n' "$expected" "$actual" >&2
        fail "$description"
    fi
}

assert_contains() {
    local needle="$1" haystack="$2" description="$3"
    if [[ "$haystack" == *"$needle"* ]]; then pass "$description"; else fail "$description"; fi
}

export RLB_SOURCE_ONLY=1 RLB_TESTING=1
# shellcheck disable=SC1091
source "$PROJECT_DIR/bin/restic-linux-backup"

assert_eq "restic-linux-backup $(<"$PROJECT_DIR/VERSION")" \
    "$(RLB_SOURCE_ONLY=0 "$PROJECT_DIR/bin/restic-linux-backup" --version)" \
    "program version matches VERSION"

filter_output="$(printf '%s\n' \
    '{"message_type":"status","percent_done":0.1}' \
    '{"message_type":"status","percent_done":0.2}' \
    '{"message_type":"error","error":"example"}' \
    '{"message_type":"summary","snapshot_id":"abc"}' | \
    filter_restic_json "$TEST_DIR/summary.json")"
assert_eq 3 "$(wc -l <<<"$filter_output")" "progress filter emits one status, errors, and summary"
assert_contains '"snapshot_id":"abc"' "$(<"$TEST_DIR/summary.json")" "progress filter captures final summary"

mkdir -p "$TEST_DIR/source with spaces" "$TEST_DIR/state"
printf '%s\n' "$TEST_DIR/source with spaces" >"$TEST_DIR/paths"
BACKUP_PATHS_FILE="$TEST_DIR/paths"
STATE_DIR="$TEST_DIR/source with spaces/state"
RESTORE_TEST_PATH="$TEST_DIR/source with spaces"
read_backup_paths
assert_eq "$TEST_DIR/source with spaces" "${BACKUP_PATHS[0]}" "paths file preserves spaces"

printf '%s\n' relative/path >"$TEST_DIR/bad-paths"
BACKUP_PATHS_FILE="$TEST_DIR/bad-paths"
if (read_backup_paths >/dev/null 2>&1); then fail "relative source path is rejected"; else pass "relative source path is rejected"; fi

mkdir -p "$TEST_DIR/bin" "$TEST_DIR/hooks" "$TEST_DIR/runtime" "$TEST_DIR/log" "$TEST_DIR/preflight-state"
printf 'test-password\n' >"$TEST_DIR/password"
printf '/\n' >"$TEST_DIR/preflight-paths"
printf '/proc\n' >"$TEST_DIR/excludes"

cat >"$TEST_DIR/bin/restic" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${1:-}" == cat && "${2:-}" == config ]] || exit 2
EOF
chmod 0755 "$TEST_DIR/bin/restic"

cat >"$TEST_DIR/hooks/10-dump" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$RLB_HOOK_PHASE" == pre-backup ]] || exit 0
printf 'consistent test dump\n' | gzip -1 >"$RLB_DUMP_DIR/test.sql.gz"
EOF
chmod 0755 "$TEST_DIR/hooks/10-dump"

cat >"$TEST_DIR/test-config" <<EOF
RESTIC_REPOSITORY="test:repository"
RESTIC_PASSWORD_FILE="$TEST_DIR/password"
BACKUP_PATHS_FILE="$TEST_DIR/preflight-paths"
EXCLUDE_FILE="$TEST_DIR/excludes"
HOOK_DIR="$TEST_DIR/hooks"
STATE_DIR="$TEST_DIR/preflight-state"
RUNTIME_DIR="$TEST_DIR/runtime"
LOG_DIR="$TEST_DIR/log"
LOCK_FILE="$TEST_DIR/lock"
BACKUP_HOST="test-host"
BACKUP_TAG="test"
MONITOR_DOCKER=false
REQUIRE_DUMPS=true
NOTIFY_PROVIDER=none
RESTIC_EXTRA_BACKUP_ARGS=()
WAIT_FOR_UNITS=()
EOF

preflight_output="$(PATH="$TEST_DIR/bin:$PATH" RLB_SOURCE_ONLY=0 RLB_CONFIG_FILE="$TEST_DIR/test-config" \
    "$PROJECT_DIR/bin/restic-linux-backup" preflight)"
assert_contains 'Verified 1 gzip dump(s)' "$preflight_output" "preflight executes and verifies a dump hook"
assert_contains 'Preflight completed successfully' "$preflight_output" "preflight reaches success path"
if find "$TEST_DIR/preflight-state" -maxdepth 1 -type d -name 'dumps.*' | grep -q .; then
    fail "preflight cleans temporary dump directory"
else
    pass "preflight cleans temporary dump directory"
fi

mkdir -p "$TEST_DIR/full-source/state" "$TEST_DIR/full-runtime" "$TEST_DIR/full-log" "$TEST_DIR/full-hooks"
printf 'restore smoke value\n' >"$TEST_DIR/full-source/restore-smoke.txt"
printf '%s\n' "$TEST_DIR/full-source" >"$TEST_DIR/full-paths"
printf '# intentionally empty\n' >"$TEST_DIR/full-excludes"
printf 'integration-password\n' >"$TEST_DIR/full-password"

cat >"$TEST_DIR/full-hooks/10-dump" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$RLB_HOOK_PHASE" == pre-backup ]] || exit 0
printf 'database dump fixture\n' | gzip -1 >"$RLB_DUMP_DIR/database.sql.gz"
EOF
chmod 0755 "$TEST_DIR/full-hooks/10-dump"

cat >"$TEST_DIR/full-config" <<EOF
RESTIC_REPOSITORY="$TEST_DIR/full-repository"
RESTIC_PASSWORD_FILE="$TEST_DIR/full-password"
BACKUP_PATHS_FILE="$TEST_DIR/full-paths"
EXCLUDE_FILE="$TEST_DIR/full-excludes"
HOOK_DIR="$TEST_DIR/full-hooks"
STATE_DIR="$TEST_DIR/full-source/state"
RUNTIME_DIR="$TEST_DIR/full-runtime"
LOG_DIR="$TEST_DIR/full-log"
LOCK_FILE="$TEST_DIR/full-lock"
BACKUP_HOST="integration-host"
BACKUP_TAG="integration"
RESTORE_TEST_PATH="$TEST_DIR/full-source/restore-smoke.txt"
MONITOR_DOCKER=false
REQUIRE_DUMPS=true
NOTIFY_PROVIDER=none
RESTIC_EXTRA_BACKUP_ARGS=()
WAIT_FOR_UNITS=()
EOF

RESTIC_REPOSITORY="$TEST_DIR/full-repository" RESTIC_PASSWORD_FILE="$TEST_DIR/full-password" restic init --quiet
full_output="$(RLB_SOURCE_ONLY=0 RLB_CONFIG_FILE="$TEST_DIR/full-config" \
    "$PROJECT_DIR/bin/restic-linux-backup" backup)"
assert_contains 'Backup completed:' "$full_output" "local-repository integration backup completes"
snapshot_total="$(RESTIC_REPOSITORY="$TEST_DIR/full-repository" RESTIC_PASSWORD_FILE="$TEST_DIR/full-password" \
    restic snapshots --host integration-host --tag integration --json | jq 'length')"
assert_eq 1 "$snapshot_total" "integration repository contains one tagged snapshot"
if find "$TEST_DIR/full-source/state" -maxdepth 1 -type f -name 'initial-validation-*' | grep -q .; then
    pass "integration backup records successful check and restore validation"
else
    fail "integration backup records successful check and restore validation"
fi

if rg -n -i '(password|secret|token)[[:space:]]*=[[:space:]]*[^$"<]' \
    "$PROJECT_DIR/bin" "$PROJECT_DIR/systemd" >/dev/null; then
    fail "managed runtime files contain no embedded credentials"
else
    pass "managed runtime files contain no embedded credentials"
fi

printf '%s\n' "1..$((passed + failed))"
printf '# passed=%s failed=%s\n' "$passed" "$failed"
((failed == 0))
