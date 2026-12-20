# sync

[Syncthing](https://syncthing.net): continuous peer-to-peer folder sync. There is no central copy. Every device that shares a folder keeps a full copy, so each one is also a backup of the others. The Pi is an always-on peer that keeps folders available while your other devices are off.

**Subclouds:** each Syncthing folder is shared with its own set of devices. For example, `Family` goes to the Pi and every family laptop, and `Work` only to the Pi and your laptops. To give a person their own space, share them a separate folder. Syncthing has no user accounts.

| | |
|---|---|
| UI | tailnet `https://sync.<tailnet>.ts.net` (`svc:sync`); 127.0.0.1:8384 locally |
| Sync | 22000 tcp/udp, LAN discovery 21027/udp |
| Data | `${SYNC_PATH}` (default `${BASE_PATH}/Sync`), config in `${CONFIG_PATH}/sync/syncthing` |

**First run:** open the UI and set a GUI user and password (Settings → GUI). Syncthing checks the Host header unless a password is set, so the tailnet address works only after that. Then add devices by ID and share folders under `/var/syncthing/data/<name>`.

**Clients:** Windows and Linux use Syncthing (SyncTrayzor on Windows), Android uses Syncthing-Fork. On iOS, use a third-party app (Möbius Sync or Synctrain); background sync there is limited. For phone photos, use the [photos](../photos) module instead.

**NTFS:** the data drive is NTFS, so turn on "Ignore Permissions" on each folder to avoid permission-change loops.

**Versioning:** turn on "Staggered File Versioning" per folder on the Pi. Then a file deleted or encrypted on one device can still be recovered, because sync alone is not a backup.
