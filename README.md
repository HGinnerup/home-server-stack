# home-server-stack

A modular home server for a Raspberry Pi that replaces cloud services with ones you own: passwords, git with CI, photos, file sync, private VPN egress and backups.
Each capability is its own Docker Compose module, a host runs only the modules you pick (also modules kept in your own repos, as extensions), and everything is reached from your own devices over Tailscale instead of the open internet.

![How it fits together: your devices reach every module on a Raspberry Pi over a private Tailscale tailnet, the internet reaches only the public proxy, modules with a VPN tunnel are marked PIA, extensions add modules of your own, and backups go to a second device](docs/images/how-it-fits-together.svg)

The diagram above shows the modules on one Raspberry Pi with their RAM estimates, who can reach them, where modules of your own come in, and where backups and CI builds can run.

## Why use it
Self-hosting a dozen services on one small board usually ends in one large compose file, ports opened on the router and secrets scattered across the setup.
This stack keeps each service separate and private:

- **Private by default.** Every web UI gets its own HTTPS name on your tailnet (`https://photos.<tailnet>.ts.net`). Nothing is public unless you put it behind the one public proxy, which itself sits behind a VPN tunnel so your home address stays hidden.
- **Modular.** Modules share no Docker network and find each other by name on the tailnet, so one can be added, removed or moved to another machine without touching the rest. Modules of your own live in their own repos and plug in as extensions.
- **One command per job.** `./stack` installs, configures, starts, updates, publishes and dumps modules, and sets up the tailnet (policy, HTTPS, Services, tags, DNS) through Tailscale's API.
- **Made for small hardware.** Every module states its RAM estimate, and `./stack list` adds them up against the machine's memory. Heavy work (CI builds, photo machine learning) can run on a stronger machine.
- **Recoverable data.** Data lives on a local disk in open formats, databases are dumped consistently, and Backrest ships versioned, encrypted backups to a second device.

It is for people who run their own server at home and want it to stay private, small and understandable.
It is in daily use on a Raspberry Pi 5 with 4 GB of RAM; the intent is in [SPEC.md](SPEC.md).

## Modules
| Module | Purpose | RAM (MB) | Reached via |
|---|---|---|---|
| [core](modules/core) | autoheal, Portainer | 60 | tailnet |
| [proxy](modules/proxy) | public entry: Nginx Proxy Manager behind PIA + deSEC, optional exit node | 200 | internet |
| [vaultwarden](modules/vaultwarden) | password manager | 60 | tailnet only |
| [adguard](modules/adguard) | AdGuard Home: ad-blocking DNS for the tailnet and LAN | 120 | DNS on port 53 (tailnet, LAN); admin UI tailnet only |
| [exitnode](modules/exitnode) | Tailscale exit nodes through PIA, per region | 80 each | tailnet |
| [git](modules/git) | Forgejo: repos, PRs, branch protection, Actions | 250 | tailnet |
| [git-runner](modules/git-runner) | Forgejo Actions runner (any host) | 300+ | n/a |
| [photos](modules/photos) | Immich photo backup | 1200 | tailnet |
| [sync](modules/sync) | Syncthing mesh sync | 150 | tailnet, peers |
| [backup](modules/backup) | Backrest/restic backups | 150 | tailnet |
| [backup-target](modules/backup-target) | restic REST server on a second device | 30 | tailnet |

Each module's README describes its services and settings.
More modules can come from extensions: repos of your own, cloned into `extensions/<name>/` ([agents/stack.md](agents/stack.md) → Extensions).

## Requirements
- A Linux host with Docker and the Compose plugin, `bash`, `python3` and `curl`. It is built for a Raspberry Pi 5 (ARM, 4 GB) running Debian.
- [Tailscale](https://tailscale.com) installed on the host, and a tailnet where you are an admin.
- A [Private Internet Access](https://www.privateinternetaccess.com) account for the modules that use a VPN tunnel (proxy, exitnode).
- A data drive for app state and bulk data. `./stack up` refuses to start when the drive's marker file is missing, so an unmounted drive never fills up with empty folders.

## Install
```sh
git clone <this repo> stack && cd stack
./stack install          # pick modules; creates .env files, generates secrets, asks for the blank values
./stack tailnet setup    # policy, HTTPS, Services, TS_AUTHKEY, tags and publishes this host (host/README.md)
./stack up
```
`./stack help` lists every command.
Host setup (data drive, Docker drop-in, Tailscale, swap and memory limits, dump timer) is in [host/](host/README.md).

## Use
```sh
./stack list                      # modules, which are enabled, and their RAM against the host's
./stack extensions                # extensions and the modules each adds
./stack enable photos && ./stack up photos
./stack ps [module]               # status
./stack logs <module> -- --since 15m <service>
./stack pull && ./stack up        # update images and apply
./stack dump                      # consistent database dumps for the backup
./stack serve apply               # publish the enabled modules on the tailnet
./stack compose <module> <args>   # any docker compose command for one module
```
Add `--dry-run` to print the docker and tailscale commands instead of running them.

## How it fits together
- **Configuration:** `.env` holds only shared keys (paths, PUID/PGID/TZ, PIA, Tailscale). `modules/<m>/.env` holds the module's own, and an extension's `.env` the keys its modules share. Compose files never hold host paths.
- **Data location:** `BASE_PATH` is an absolute path, or a path relative to the repo (`./data`, which can be a symlink). App data lives in `${CONFIG_PATH}/<module>/<app>`, not in Docker volumes.
- **Tailnet:** each module lists its UIs in `module.conf` (`SERVE`). `./stack serve apply` publishes them as Tailscale Services (`https://<name>.<tailnet>.ts.net`, plus HTTP 80 and the app's usual ports, e.g. `http://photos.<tailnet>.ts.net:2283`), or on host ports with `TS_SERVE_MODE=port`. Modules share no Docker network: the public proxy is a tailnet node too, and forwards to those service names.
- **Access:** `./stack tailnet setup` tags each host and grants it only the Services its modules list in `NEEDS`. The public proxy may reach only the services meant to be public; the password vault, Portainer and the backup UI are never public.
- **Backups:** `./stack dump` writes consistent database dumps to `${CONFIG_PATH}/_dumps`, and Backrest ships them, with the data, to `backup-target`.

## Technically interesting parts
- **A module contract instead of one compose file.** Each module is a folder with `compose.yaml`, `.env.example` and a `module.conf` that declares its dependencies, RAM, tailnet names, the Services it needs and optional `dump()` and `prepare()` hooks. The `./stack` CLI (Bash) runs each as its own Compose project and resolves the dependency order ([agents/stack.md](agents/stack.md)).
- **Tailnet as code.** `./stack tailnet setup` brings the tailnet in line with the enabled modules through Tailscale's API and asks before it changes anything; a second run reports nothing to change. It merges the stack's policy into the live one with [lib/policy-merge.py](lib/policy-merge.py), which adds what is missing and keeps the live file's comments and layout, and never removes anything.
- **VPN tunnels that heal themselves.** Services that share a WireGuard gateway's network namespace check for the default route and restart when the tunnel reconnects, so they reattach to the new namespace without manual work.
- **Leak-proof exit nodes.** A Tailscale exit node runs inside each PIA tunnel, and [lib/exit-forward.sh](lib/exit-forward.sh) drops any tailnet traffic that would leave outside the tunnel. The rule sits in the mangle table, because Tailscale's own forward chain accepts tailnet traffic before ordinary filter rules are reached.
- **Extensions without forks.** Modules kept in other repos (private ones, for example) plug in from `extensions/<name>/` with the same contract, their own shared settings and their own part of the tailnet policy; `tests/run.sh` checks loading, leaving out and listing them.
- **Operated, not just written.** Real failures on the Pi (corrupt SD card reads, containerd metadata corruption, memory exhaustion during the first photo upload, a sidecar restart loop) shaped the host setup in [host/](host/README.md) and the notes in [agents/](agents/).

## Limits
- It runs on one host at a time per module; there is no high availability or multi-node orchestration.
- PIA is the only VPN provider and Tailscale the only private network.
- It has been run on one Raspberry Pi 5 with 4 GB of RAM. All modules together need more than that, so the host relies on zram, a swap file and memory limits ([agents/host.md](agents/host.md)).
- The data drive is NTFS so it stays readable from Windows; databases on it are therefore backed up as logical dumps, not raw files.
- Secrets are kept in git-ignored `.env` files on the host.

## Layout
```
stack                 CLI
.env.example          shared settings
lib/                  shared compose fragments and scripts (PIA gateway, Tailscale sidecar, exit-node forwarding, policy merge)
modules/<m>/          compose.yaml, .env.example, module.conf, README.md
extensions/<name>/    modules added from another repo (git-ignored; agents/stack.md → Extensions)
tests/                checks: tests/run.sh
host/                 host config, systemd units, tailnet policy
SPEC.md, AGENTS.md, agents/   intent and operating notes
```

## About
A personal project by Henrik Ginnerup.
It was built with Claude Code as a coding agent: [AGENTS.md](AGENTS.md) and [agents/](agents/) hold the operating notes that let a person or an agent run the server safely.
