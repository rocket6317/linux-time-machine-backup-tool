# Contributing

Thank you for helping improve `restic-linux-backup`.

1. Open an issue before large behavioral or configuration changes.
2. Never include real credentials, repository keys, hostnames, or personal data.
3. Keep destructive repository operations narrowly scoped and documented.
4. Add tests for changes to retention, hooks, parsing, locking, or cleanup.
5. Run `make check`, `make test`, and `make deb` before submitting a pull
   request.

Shell code should use `set -Eeuo pipefail`, arrays for argument lists, quoted
expansions, cleanup traps for temporary data, and root-only permissions for
sensitive files. Changes must preserve existing user configuration on upgrade.
