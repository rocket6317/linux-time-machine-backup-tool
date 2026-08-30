# Configuration reference

The main configuration is a root-owned Bash file. This permits correctly
quoted arrays without unsafe string splitting. Treat it as executable root
configuration: never copy unreviewed content into it.

## Required settings

| Setting | Purpose |
| --- | --- |
| `RESTIC_REPOSITORY` | Restic repository URL, such as `sftp:host:/path`, `s3:...`, or `rclone:remote:path` |
| `RESTIC_PASSWORD_FILE` | Absolute path to the root-only restic repository password file |

The password file must be owned by `root:root` and inaccessible to group and
others. The application never accepts a repository password on its command
line.

## Sources and exclusions

| Setting | Default | Purpose |
| --- | --- | --- |
| `BACKUP_PATHS_FILE` | `/etc/restic-linux-backup/paths` | One absolute source path per line |
| `EXCLUDE_FILE` | `/etc/restic-linux-backup/excludes` | Restic exclusion patterns |
| `STATE_DIR` | `/var/lib/restic-linux-backup` | Persistent state and temporary database dumps |
| `RESTORE_TEST_PATH` | `/etc/hostname` | Small source file restored and compared after the first snapshot in a repository |
| `RESTIC_EXTRA_BACKUP_ARGS` | `()` | Bash array of additional reviewed restic backup arguments |

`STATE_DIR` and `RESTORE_TEST_PATH` must be beneath a configured source path.
The runner uses `--one-file-system`; list separate source filesystems explicitly.

Example additional arguments:

```bash
RESTIC_EXTRA_BACKUP_ARGS=(--compression max --read-concurrency 4)
```

Do not place passwords, password commands, or untrusted input in this array.

## Snapshot identity and retention

| Setting | Default | Purpose |
| --- | --- | --- |
| `BACKUP_HOST` | Short hostname | Restic snapshot host |
| `BACKUP_TAG` | `system` | Tag used for backup, retention, and statistics |
| `KEEP_DAILY` | `7` | Daily snapshots retained |
| `KEEP_WEEKLY` | `4` | Weekly snapshots retained |
| `KEEP_MONTHLY` | `12` | Monthly snapshots retained |

Retention considers only snapshots matching both `BACKUP_HOST` and
`BACKUP_TAG`. Grouping is by host and tag rather than path, allowing dump
directory names and explicitly listed filesystems to evolve safely.

## Repository transport

| Setting | Default | Purpose |
| --- | --- | --- |
| `RCLONE_CONFIG` | unset | Root-only rclone configuration when using an rclone backend |
| `TRANSPORT_CHECK_TARGET` | unset | Optional rclone path checked before restic access |
| `BACKUP_HOME` | `/root` | HOME used by restic and backend helpers |

Leave the rclone settings unset for native restic backends. When configured,
the rclone file must be owned by root and inaccessible to group/others.

## Hooks and application dumps

| Setting | Default | Purpose |
| --- | --- | --- |
| `HOOK_DIR` | `/etc/restic-linux-backup/hooks.d` | Executable hooks, run in bytewise filename order |
| `REQUIRE_DUMPS` | `false` | Fail if pre-backup hooks produce no `.gz` files |

Only executable regular files run. Production hooks and the hook directory
must be root-owned and not writable by group/others. Every `.gz` below the
temporary dump directory is checked with `gzip -t` before backup begins.

## Coordination and monitoring

| Setting | Default | Purpose |
| --- | --- | --- |
| `WAIT_FOR_UNITS` | `()` | Bash array of systemd units that must become inactive first |
| `MAX_UNIT_WAIT_SECONDS` | `21600` | Maximum total wait time |
| `MONITOR_DOCKER` | `auto` | `auto`, `true`, or `false`; compare running container names before/after |

Example:

```bash
WAIT_FOR_UNITS=(local-filesystem-backup.service)
```

The local lock prevents concurrent backup, preflight, and check processes on
the same host. Restic's repository lock provides the remote-side guard.

## Integrity maintenance

| Setting | Default | Purpose |
| --- | --- | --- |
| `CHECK_SUBSETS` | `20` | Divide repository packs into rotating deterministic subsets |

Each successful scheduled check advances to the next subset. With the default,
twenty successful monthly runs address every subset position without reading
the entire repository each month. Normal repository evolution means this is
ongoing sampling, not a substitute for periodic recovery exercises.

## Notifications

| Setting | Default | Purpose |
| --- | --- | --- |
| `NOTIFY_PROVIDER` | `none` | `none` or `ntfy` |
| `NTFY_ENV_FILE` | unset | Root-only environment file containing ntfy settings |

Required ntfy variables are `NTFY_URL`, `NTFY_TOPIC`,
`NTFY_PUBLISHER_USER`, and `NTFY_PUBLISHER_PASSWORD`. Authentication is passed
to curl through standard input rather than process arguments. Credentials are
not included in success/failure messages.
