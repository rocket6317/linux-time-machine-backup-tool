# Architecture and lifecycle

## Backup flow

1. Acquire the host-local `flock` lock.
2. Wait for configured systemd units to become inactive.
3. Validate configured source paths and restore-test coverage.
4. Check the optional rclone transport and decrypt the restic repository
   configuration.
5. Record currently running Docker containers when monitoring is enabled.
6. Create a root-only temporary dump directory beneath persistent state.
7. Execute pre-backup hooks and verify every gzip output.
8. Back up configured local filesystems directly with restic encryption and
   `--one-file-system` boundaries.
9. Apply retention to the selected host/tag and prune unreferenced repository
   data.
10. For a repository/host/tag combination not previously validated on this
    machine, run `restic check`, restore the configured smoke-test file with
    verification, and compare its bytes to the source.
11. Verify containers recorded at the start are still running.
12. Execute post-backup hooks, publish a summary, and remove temporary dumps.

The first-validation marker and integrity subset cursor include a hash of the
repository URL, host, and tag. Pointing the same installation at a different
repository therefore triggers a fresh check and restore test.

## Consistency model

The filesystem portion is an online restic snapshot. It is suitable for normal
files and applications whose files are independently recoverable, but it is
not an atomic block-level snapshot. Databases and similarly stateful services
should use native logical dump hooks. Exclude their live storage when that copy
would be unsafe, redundant, or misleading during recovery.

Hooks finish before upload. Services continue running during a potentially
long remote transfer; database downtime is not tied to repository throughput.

## Failure behavior

The runner uses `set -Eeuo pipefail`. Failures in transport checks, hooks, dump
verification, restic, retention, restore comparison, or container continuity
produce a nonzero systemd result and a high-priority notification when ntfy is
configured. Temporary dump and runtime paths are removed by an exit trap.

Authentication-like messages (including reauthentication, trust, session,
401, and 403 failures) add a targeted credential-renewal hint. The tool never
initializes a repository as an automatic response to access failure.

## Destructive scope

The only routine repository mutation beyond adding snapshots is:

```text
restic forget --host HOST --tag TAG --group-by host,tags \
  --keep-daily N --keep-weekly N --keep-monthly N --prune
```

The runner has no repository-init, repository-delete, snapshot-delete, or
unlock command. Administrative recovery operations remain explicit restic
commands outside this tool.

## Trust boundaries

- The host root account and root-authored configuration/hooks are trusted.
- The repository transport can read/write encrypted repository objects but
  does not receive plaintext file contents from restic encryption at rest.
- Possession of transport credentials can still permit repository deletion or
  rollback; use provider-side retention/versioning where available.
- Possession of the restic password permits decryption. Back it up separately
  from the repository and transport credentials.
- Notifications contain operational metadata, not credentials or file lists.
