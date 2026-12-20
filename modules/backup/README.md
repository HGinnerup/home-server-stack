# backup

[Backrest](https://github.com/garethgeorge/backrest), a web UI and scheduler for [restic](https://restic.net). Backups are encrypted, deduplicated and versioned, and go to a repository on another device: ideally the [backup-target](../backup-target) module on a second machine, or any restic backend (SFTP, S3, B2).

| | |
|---|---|
| UI | tailnet `https://backup.<tailnet>.ts.net` (`svc:backup`) |
| Sees | all of `BASE_PATH`, read-only, at `/userdata` |
| State | `${CONFIG_PATH}/backup/backrest` (keep a copy of the repository password elsewhere: without it the backups can't be read) |

**Consistent databases:** never back up live database folders. Install the host timer in [host/](../../host) that runs `./stack dump` nightly at 02:30. It writes Postgres/SQLite dumps to `${CONFIG_PATH}/_dumps`. Schedule the Backrest plan after that (e.g. 03:30).

**Suggested plan:**
- include `/userdata/server_config` (app config + `_dumps`), `/userdata/Photos`, `/userdata/Sync`, plus any bulk data you can't get back otherwise
- exclude the raw database folders (`/userdata/server_config/photos/immich/postgres` and those of extension modules; their dumps are in `_dumps`), `**/cache`, and anything that can be fetched again
- retention: 7 daily, 4 weekly, 12 monthly; run a check monthly.

**Restore test:** restore a dump into a scratch folder now and then. A backup that has never been restored is not a known-good backup.

**Target:** repository URL `rest:https://<user>:<pass>@backup-target.<tailnet>.ts.net/<user>/`.
