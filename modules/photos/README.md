# photos

[Immich](https://immich.app): automatic photo and video backup from iOS and Android, with timeline, albums, sharing and multiple users. Covers the Google Photos workflow: the app uploads in the background, then **"Free up space"** removes local copies that are safely on the server.

| Service | Notes |
|---|---|
| immich-server | UI and API on 2283, tailnet `https://photos.<tailnet>.ts.net` (`svc:photos`) |
| immich-db | PostgreSQL with VectorChord, data in `${CONFIG_PATH}/photos/immich/postgres` |
| immich-redis | Valkey cache |
| immich-ml | profile `ml`: smart search, faces, duplicates. Off by default (RAM) |

**Env** (`modules/photos/.env`): `IMMICH_VERSION`, `IMMICH_UPLOAD_PATH` (default `${BASE_PATH}/Photos`), `IMMICH_DB_PASSWORD` (generated), and the ML choice (see the example file).

**Phones:** install the Immich app, server URL `https://photos.<tailnet>.ts.net`, with Tailscale running on the phone. Turn on background backup, then use "Free up space" in the app.

**Desktops:** the web UI, or the [Immich CLI](https://immich.app/docs/features/command-line-interface) for bulk imports. An existing photo folder can be added read-only as an external library.

**Memory:** immich-server has `mem_limit: 1536m`, and the Pi is short on RAM (agents/host.md → Memory). Before a big first import, set Administration → Settings → Job settings: concurrency 1 for Thumbnail generation, Extract metadata and Transcode videos. Uploads still work; processing takes longer. Raise it again once the backlog is done.

**Upgrades:** read the release notes before raising `IMMICH_VERSION`; Immich sometimes has breaking changes.

**Backup:** `./stack dump photos` writes `${CONFIG_PATH}/_dumps/photos/immich.dump`. Immich also makes its own nightly database dumps in `${IMMICH_UPLOAD_PATH}/backups`. Back up the upload path together with the dump.
