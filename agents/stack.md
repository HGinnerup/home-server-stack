# The stack CLI and module contract

## How `./stack` runs a module

```
docker compose -p stack-<m> --project-directory modules/<m> -f modules/<m>/compose.yaml \
  --env-file .env --env-file modules/<m>/.env
```

- The module `.env` wins over the root `.env`. Variables exported in the shell win over both.
- A module from an extension runs from its own folder, with the extension's `.env` between the two (see Extensions).
- `BASE_PATH` is resolved by the CLI (a relative path becomes relative to the repo root) and exported, so `${BASE_PATH}` references in either env file follow it.
- `COMPOSE_PROFILES` in a module `.env` switches optional services on (e.g. photos `ml`).
- Modules with `INSTANCES_KEY` run once per listed value (exitnode: one project per region, with `EXITNODE_REGION` and `STACK_INSTANCE` set).
- `up` checks `STACK_MOUNT_MARKER` first.

## module.conf

Sourced by bash:

| Key | Meaning |
|---|---|
| `DESCRIPTION` | one line, shown by `list`/`install` |
| `REQUIRES=(…)` | modules that must be enabled too; `enable` adds them, `disable` refuses to orphan them |
| `RAM_MB` | rough steady-state estimate, summed by `list` |
| `SERVE=("<name> <target> <proto>:<port>…" …)` | `serve apply` runs `tailscale serve --service=svc:<name> --<proto>=<port> <target>` for each port (`https`, `http`, `tcp`). Convention: `https:443`, `http:80`, the app's default ports, and any port already in use here. Ports belong to the service, so two services can share a port number; only the host-side target ports must differ. Port mode serves each target once, on its own port, with the first listener's protocol |
| `NEEDS=("<service> <proto>:<port>…" …)` | Services on the tailnet the module connects to, e.g. `"git tcp:443"`. `tailnet setup` grants them to this host's tag (`tag:host-<hostname>`); nothing else is reachable from the host |
| `HOST_PORTS=(<proto>:<port>…)` | ports on this host's own tailnet address that tailnet members and tagged devices (`autogroup:member`, `autogroup:tagged`) may reach, for what a Service can't carry (UDP): adguard `udp:53 tcp:53` |
| `TAILNET_DNS=1` | the module serves DNS: `tailnet setup` adds this host's Tailscale IP as the first global nameserver, `9.9.9.9` as the fallback, and turns on Override DNS servers |
| `INSTANCES_KEY`, `INSTANCE_VAR` | multi-instance modules (see above) |
| `dump()` | optional: write a consistent copy into `$DUMP_DIR`; may use `$CONFIG_PATH` and `dc` (docker compose for the module) |
| `prepare()` | optional: runs before the module's `up`, e.g. to seed a config file once (adguard); may use `$CONFIG_PATH`, `$MODULE_DIR` (its own folder), `env_get FILE KEY` and `sudo_if_needed CMD…` (for folders the containers created as root). A failure stops `up` |

## Extensions

An extension adds modules from outside this repo, so a host can run modules that are kept private or elsewhere.
- It is a folder `extensions/<name>/`, usually a git clone or a symlink to one; `extensions/` is ignored by git.
- Its modules are `extensions/<name>/modules/<m>/`, with the same contract as `modules/<m>/`.
- Keys its modules share go in `extensions/<name>/.env.example`; `./stack init` and `enable` create its `.env`, layered after the root `.env`, so it can refer to `${BASE_PATH}`.
- Its compose files reach the shared fragments in `lib/` as `${STACK_LIB}/<file>`, which the CLI sets; paths like `../../lib` would not resolve from there.
- A module name is unique across the core and every extension: the CLI refuses to run while two folders hold the same name.
- `./stack extensions` lists the extensions and their modules; `list`, `install` and `enable` show their modules like the core's.
- Without the extension its modules don't exist: `list` marks an enabled one with `!`, and the commands that act (`up`, `serve`, `tailnet`, …) refuse until the extension is back or the module is disabled. Its containers keep running until then.

Compose's own `include` was not used: it merges files into one project, and every module here is its own project with its own env files.

## Checks

`tests/run.sh` runs the CLI's checks in a throwaway copy with test values (no containers, no tailnet): loading an extension, leaving it out and listing it.
`tests/render.sh <stack> [<extension>…]` prints what the CLI produces with every module enabled (list, help, each module's compose config, the dry-run commands), to compare two versions with `diff`.

## Data

Persistent data lives in `${CONFIG_PATH}/<module>/<app>` (bind mounts; `./stack config` rejects a mount under `${CONFIG_PATH}` outside the module's folder). Bulk data stays in the module's own path key, or its extension's (`IMMICH_UPLOAD_PATH`, `SYNC_PATH`, `BACKUP_TARGET_PATH`). Docker named volumes only for caches that are rebuilt when lost, with a comment saying so (git-runner `dind`/`certs`, photos `model-cache`): they live on the SD card. Folders under `server_config` are created by the containers as root, so moving them needs sudo.

## Networks

- Every module has its own project network; no Docker network is shared between modules. Modules reach each other only over the tailnet, by service name.
- Ports are published for `tailscale serve`, on `127.0.0.1` where nothing else needs them. Open on the LAN: UIs in a VPN gateway's namespace (the gateway publishes them), NPM 80/443/81, Portainer, Forgejo SSH 2222, Syncthing 22000/21027, Immich 2283, AdGuard DNS 53 (UDP and TCP, on every address: the tailnet reaches it at the host's Tailscale IP).
- The public proxy is a tailnet node (`public-proxy`, a sidecar in its tunnel) and forwards to `http://<svc>.<tailnet>.ts.net:<port>`. The tailnet policy limits it to the services meant to be public.

## VPN gateways

All are `thrnz/docker-wireguard-pia`, based on `lib/pia-gateway.yaml` (extension modules use it too, as `${STACK_LIB}/pia-gateway.yaml`).

| Gateway | Module | Forwarded port goes to | Script |
|---|---|---|---|
| `gluetun-nginx` | proxy | NPM 443 (DNAT on wg0) + deSEC update | `modules/proxy/pia-port-forward.sh` |
| `pia-exit-<region>` | exitnode | none (forwarding for `tailscale0`) | `lib/exit-forward.sh` |

Tailscale runs inside a gateway's namespace as a sidecar from `lib/tailscale-sidecar.yaml` (exitnode, proxy). All sidecars log in with the one OAuth client secret in `TS_AUTHKEY`, and each sets its own tag with `--advertise-tags`. Exit-node gateways run `lib/exit-forward.sh` as `POST_UP`: it drops traffic from `tailscale0` that would leave anywhere but `wg0`, in the mangle table because Tailscale's `ts-forward` chain accepts tailnet traffic first in filter/FORWARD. `gluetun-nginx` can be an exit node too (`PROXY_EXIT_NODE=1`).

Services sharing a gateway's namespace (`network_mode: service:<gateway>`) use this healthcheck: `grep -q '00000000' /proc/net/route || kill 1` (every 30 s, 60 s start period, 10 retries). When the tunnel reconnects the default route disappears, the container kills its own PID 1, and `restart: unless-stopped` re-attaches it to the new namespace. `depends_on … restart: true` also restarts it when the gateway is recreated.

Tailscale sidecars run the same check, and in addition turn `unhealthy` while the node is not logged in, so autoheal restarts them; they don't kill PID 1 for that.
Docker runs healthchecks every 5 s during the start period (its default start interval), so a `kill 1` there fires before a login can complete: that caused a restart loop of `ts-public-proxy` (2026-12-19).

## Healthchecks and autoheal

autoheal (core) restarts every container that turns `unhealthy`. If many unrelated containers are unhealthy at once, suspect Docker/containerd, not the apps: healthchecks can't run while containerd is down. A wrong healthcheck causes a restart loop, so add one only after checking that its command exists in the image.

## Triage order

1. `systemctl is-active containerd docker`. If either is not `active`, look at `journalctl -u containerd -u docker` before restarting anything; a corrupt containerd metadata store has looked like this before.
2. `./stack ps <module>`, then `./stack logs <module> -- --since 15m <service>`.
3. Health details: `docker inspect --format '{{json .State.Health}}' <container>`.
4. Only VPN-bound services failing: check the gateway's logs.
5. `docker logs autoheal-stack-autoheal-1` shows the restarts it made.
