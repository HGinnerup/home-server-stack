# home-server-stack

Modular Docker Compose home server for a Raspberry Pi. Every module in `modules/` is a separate compose project, managed by `./stack`. Intent: [SPEC.md](SPEC.md). Overview: [README.md](README.md).

## Quick facts

| | |
|---|---|
| Host | a host's own facts (name, address, user, hardware, drive, incident log) are not in this repo: read the `AGENTS.md` of the extension in `extensions/` that describes the host, if there is one |
| Workspace | the clone of this repo on the host; `.env`, `modules/*/.env`, `extensions/` and `modules.enabled` are local only |
| Extensions | modules kept in other repos, cloned into `extensions/<name>/` (agents/stack.md → Extensions); `./stack extensions` lists them |
| Compose projects | `stack-<module>` (`stack-exitnode-<region>` per region) |
| App data | the data drive at `${BASE_PATH}`, tree `${CONFIG_PATH}/<module>/<app>`; NTFS stays readable from Windows. A hard reset can leave it dirty, and Docker then won't start (agents/host.md → Storage) |
| Outside Docker | Tailscale (host, used by `./stack serve`) |

Details: [agents/stack.md](agents/stack.md) (CLI, module contract, extensions, VPN pattern, healthchecks) · [agents/host.md](agents/host.md) (host setup: storage, memory) · [agents/storage-database.md](agents/storage-database.md) (NTFS, databases, backups) · `modules/<m>/README.md` (per module).

## Common commands

```sh
./stack list                      # modules, enabled, RAM
./stack ps [module]               # status
./stack logs <module> -- --since 15m <service>
./stack up [module]               # start/apply changes
./stack compose <module> <args>   # any docker compose command for one module
systemctl status containerd docker --no-pager
```

If `docker` commands hang, check containerd first (agents/stack.md → Triage order).

## Rules

1. **Secrets:** `.env` and `modules/*/.env` hold PIA, Tailscale, deSEC, database and app secrets. Read single keys with `grep '^KEY=' <file>`; never print a whole file. Use `docker inspect --format` with specific fields: plain `docker inspect` dumps secrets. Never commit `.env` files.
2. **Configuration placement:** a key used by one module goes in that module's `.env.example`; only keys shared by several modules go in the root `.env.example`, or in an extension's `.env.example` when only its modules share them. Compose files hold no host paths; use `${BASE_PATH}`, `${CONFIG_PATH}` or a path key of the module or its extension. App data goes in `${CONFIG_PATH}/<module>/<app>`, not in Docker volumes (agents/stack.md → Data).
3. **Keep the USB drive NTFS.** It must stay readable on Windows; don't propose moving the data to ext4. Check ownership with `ls -ln` before changing permissions.
4. **Ask the user before** recreating containers, deleting volumes or images, changing Docker/containerd state, or writing to a database directory. Take a verified backup (`./stack dump <module>`) before any database write.
5. **Privileges:** you connect as the host's user (see its notes). `sudo` asks for a password unless the user ran `sudo -v` recently. If it fails, give the user the exact command.
6. **Collect evidence before restarting anything.** autoheal restarts unhealthy containers within seconds and erases the state you are investigating.
7. **Private by default:** don't publish a new service on the public proxy unless asked. Vaultwarden, Portainer and Backrest stay tailnet-only.
8. **Write lasting lessons into the right file:** module behaviour in its README, operations in `agents/*.md`, facts and incidents of one host in its extension's notes; one fact in one place, with a date for anything tied to one incident.
9. **Tasks** come from the board, where the checkout has one (`.devtool/features/`).

## Adding a module

Copy an existing module folder. It needs `compose.yaml`, `module.conf` (see agents/stack.md), a `README.md`, and an `.env.example` if it has keys of its own. Mark generated secrets as `KEY= # generate`. Validate with `./stack config <module>`, then add it to the module table in README.md. If it connects to a Service on the tailnet, list it in `NEEDS` (see agents/stack.md); `./stack tailnet setup` adds its tags, approvals and grants to the tailnet policy.
