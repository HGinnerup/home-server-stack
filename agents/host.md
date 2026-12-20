# Host

How a host for this stack is set up, in general.
A host's own facts (name, address, user, hardware, drive, incidents) live in its private notes, usually the `AGENTS.md` and `notes/` of the extension that describes it.

## Storage

| Mount | Use |
|---|---|
| `/` (SD card or other OS disk) | OS, `/var/lib/docker`, `/var/lib/containerd` (all images and container layers) |
| the data drive (e.g. `/mnt/data`, NTFS) | `${BASE_PATH}`: all app config, the databases, bulk data, and a second swap tier |

- Mount the data drive with a systemd mount unit rather than fstab, enabled from the device (`WantedBy=dev-disk-by\x2duuid-<UUID>.device`), so it mounts whenever the drive appears and boot never waits for it. Options for ntfs3: `uid=1000,gid=1000,umask=0002,noatime`.
- Keep Docker from starting without the drive: don't enable `docker.service`; a drop-in on the mount unit (`Wants=docker.service`) starts it, and a drop-in on `docker.service` checks the marker file with `ExecStartPre=/usr/bin/test -f <mount>/.drive_is_present`. `./stack up` checks the same marker (`STACK_MOUNT_MARKER`).
- ntfs3 keeps per-file owners: check `ls -ln` before assuming who owns a path.
- Keep at least 5 GB free on `/`: Docker's runtime state lives there.
- **Dirty NTFS blocks Docker:** after a hard reset with the drive mounted, ntfs3 refuses it (`volume is dirty and "force" flag is not set!` in `journalctl -k`), the mount unit fails and Docker doesn't start. Repair with `chkdsk X: /f` on Windows (preferred, a real check), or `sudo ntfsfix -d <device>` on the host with the drive unmounted (only clears the flag). Don't mount with `force`.
- A USB drive can end up at USB 2.0 speed: `lsusb -t` should show it at 5000M with the `uas` driver. Move it only with Docker stopped and the drive unmounted.

## Memory

The modules a host runs can add up to more than its RAM (`./stack list`).
When the actively used memory doesn't fit, the kernel keeps evicting program files and reading them back from disk, and a small board hangs instead of killing anything.
These layers keep it alive:

1. **Swap in two tiers:** compressed zram first (high priority), then a swap file on the data drive (low priority), bound to the drive's mount unit so it is off when the drive is missing. The swap file holds raw memory pages, secrets included, and is readable wherever the drive is plugged in.
2. **Per-container limits** (`mem_limit`) on the big stateless apps only (immich-server, the git-runner's dind). A spike kills a process inside that container, and autoheal or the restart policy brings it back. Databases get no limit.
3. **Databases are exempt from killing:** `oom_score_adj: -1000` on the database containers. PostgreSQL and SQLite survive a killed process anyway (WAL/journal); this keeps them out of it.
4. **earlyoom** as the last resort: only when available RAM *and* free swap are both low does it stop one process, preferring the heavy stateless apps, never databases or system daemons.

Killing a process loses nothing it has already written; a hang ends in a hard reset, which loses unflushed writes and can leave NTFS dirty.

**Memory cgroup:** the Raspberry Pi kernel boots with `cgroup_disable=memory` (added by the firmware, not in `cmdline.txt`). Without it Docker ignores `mem_limit` and `docker stats` shows `0B / 0B`. Append ` cgroup_enable=memory` to the single line in `/boot/firmware/cmdline.txt` and reboot. Checks: `swapon --show`, `grep -w memory /sys/fs/cgroup/cgroup.controllers`, `docker info --format '{{.MemoryLimit}}'` prints `true`.

## Portainer and autoheal

Both are the [core](../modules/core) module. autoheal watches **every** container (`AUTOHEAL_CONTAINER_LABEL=all`) and restarts any that is `unhealthy`, checking every 5 seconds. To diagnose without interference, `docker stop autoheal-stack-autoheal-1`, and start it again afterwards.

## SD card, watchdog and write tuning

For a host whose OS and Docker data live on an SD card (files in `host/etc/`):
- systemd drives the hardware watchdog; a long SD write stall can trip a 1-minute timeout and hard-reset the board. `system.conf.d/watchdog.conf` sets `RuntimeWatchdogSec=5min`.
- The journal is persistent (`journald.conf.d/size.conf`, 100 MB cap). After a crash, run `journalctl -b -1 -n 200`.
- Smaller write buffers shorten the stalls: `sysctl.d/90-sd-writeback.conf` (`vm.dirty_background_bytes=16777216`, `vm.dirty_bytes=50331648`). Apply with `sudo sysctl --system`.
- **On a fast card or SSD:** delete the writeback and watchdog files, then reboot, to restore the defaults.
- A failing card can return silently corrupted data on read. Don't clone a suspect card; install a fresh OS on a new one.
