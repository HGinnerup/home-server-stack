# Storage and databases

## Layout on the data drive (`${BASE_PATH}`)

- `server_config/<module>/<app>`: per-app config, bind-mounted into the containers (one folder per module)
- `server_config/_dumps/<module>/`: the database dumps of `./stack dump`
- bulk data in the folders the modules' path keys name (`IMMICH_UPLOAD_PATH`, `SYNC_PATH`, …)

Ownership on NTFS is mixed: ntfs3 keeps per-file owners, and database folders are often owned by the container's user (UID 999 for PostgreSQL). The host may have no account for that UID, so `sudo -u 999 test ...` on the host proves nothing. Test access from inside the container: `./stack compose <module> run --rm --no-deps <db service> ls -ln <data dir>`.

## Databases on NTFS

- Running PostgreSQL or SQLite on NTFS (ntfs3) is a known risk: fsync and permission behaviour differ from ext4. The drive stays NTFS so it is readable from Windows; take backups regularly.
- PostgreSQL with data checksums can be checked without writing anything, with the database stopped:
  ```sh
  ./stack compose <module> stop <db service>
  ./stack compose <module> run --rm --no-deps <db service> pg_checksums --check -D <PGDATA>
  ```

## Backups

- Consistent backups while the databases run: `./stack dump` (nightly via the host timer) writes `${CONFIG_PATH}/_dumps/<module>/`: `pg_dump -Fc` for photos (and any module with a `dump()` hook), `vaultwarden backup` for Vaultwarden, `forgejo dump` for git. Backrest ([backup module](../modules/backup)) ships them to `backup-target`.
- Databases on the drive: Immich PostgreSQL (`server_config/photos/immich/postgres`), Vaultwarden and Forgejo SQLite, plus those of extension modules. The dumps are the safety net.
- A `tar` of a PostgreSQL data folder is only consistent while the container is stopped.

## Never do without a backup and the user's approval

`pg_resetwal`, deleting WAL files, `initdb` over an existing cluster, running `ntfsfix`/`chkdsk` on the mounted drive.
