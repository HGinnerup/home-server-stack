# backup-target

[restic REST server](https://github.com/restic/rest-server) for a **second device** (another Pi, a NAS, a PC at a relative's home). The [backup](../backup) module on the main server sends its restic backups here over the tailnet.

On the second device: clone this repo, set `BASE_PATH` in `.env`, then `./stack init && ./stack enable backup-target && ./stack up && ./stack serve apply`.

| | |
|---|---|
| URL | `https://backup-target.<tailnet>.ts.net` (`svc:backup-target`) |
| Data | `${BACKUP_TARGET_PATH}` (default `${BASE_PATH}/restic`) |
| Mode | append-only, private repos (one per user) |

**Add a user** (one per source server):
```sh
docker exec -it restic-rest-server create_user <user>
```

**Pruning:** append-only means the source can't delete old snapshots. To prune, run `restic forget --prune` on this device against the local folder, or restart the server without `--append-only` for the duration.
