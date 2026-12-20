# Host configuration

Host-level files that keep a Pi stable, plus the pieces that run outside Docker. Paths under `etc/` mirror `/etc` on the host.
Files for one host only (its data drive's mount and swap units, its memory setup, anything else it runs) belong in its private extension's `host/` folder; [agents/host.md](../agents/host.md) describes the pattern.

**Install on a fresh OS:**
```sh
sudo cp -r host/etc/. /etc/
sudo systemctl daemon-reload && sudo sysctl --system && sudo systemctl restart systemd-journald
```

| File | Purpose | Keep on good storage (SSD)? |
|---|---|---|
| `etc/systemd/journald.conf.d/size.conf` | Persistent journal, 100 MB cap, so crash causes survive a reboot (`journalctl -b -1`). | Yes |
| `etc/systemd/system.conf.d/watchdog.conf` | Watchdog timeout 5 min instead of 1 min, so an SD write stall doesn't hard-reset the Pi. | No: delete |
| `etc/sysctl.d/90-sd-writeback.conf` | Small dirty-page limits so SD write stalls stay short. | No: delete |

**Nightly database dumps** (before the Backrest backup at 03:30):
```sh
for u in stack-dump.service stack-dump.timer; do
  sed -e "s|@STACK_DIR@|$PWD|" -e "s|@STACK_USER@|$USER|" host/systemd/$u | sudo tee /etc/systemd/system/$u >/dev/null
done
sudo systemctl daemon-reload && sudo systemctl enable --now stack-dump.timer
```

**Tailscale** (for `./stack serve`):
```sh
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up                        # log in; ./stack tailnet setup then gives the host its tag
sudo tailscale set --operator=$USER      # lets ./stack serve run without sudo
```

**Who reaches what.** Each identity reaches only what it needs:
- **Admins** (`autogroup:admin`) reach every device and Service, the internet through exit nodes, and SSH into tagged hosts.
- **Other people** reach their own devices and only what a grant in `tailnet-policy.local.hujson` gives them, aimed at Service tags (`tag:photos`, …), so grants keep working when a module moves to another server. Copy [tailnet-policy.local.example.hujson](tailnet-policy.local.example.hujson); the copy is not in git because it holds email addresses. Each app still has its own accounts on top.
- **Each server** has its own tag, `tag:host-<hostname>` (or `TS_HOST_TAG` in `.env`). Its Services are auto-approved only on that tag, so a server can't take over another server's names. It reaches only what its modules list in `NEEDS` (`module.conf`), e.g. backup → `svc:backup-target`, git-runner → `svc:git`.
- **Tailnet members and tagged devices** (other servers) may also reach the ports a module lists in `HOST_PORTS` on a server's own tailnet address: DNS (53) when [adguard](../modules/adguard) runs there.
- **Containers on the tailnet** have their own tags: `tag:exitnode`, and `tag:public-proxy`, which reaches only the Services NPM publishes.

**Tailnet setup:** `./stack tailnet setup` on each server does the admin-console work in one go, and asks before changing anything:
- adds to the tailnet policy what it lacks (the same as `./stack tailnet policy`, below);
- turns on MagicDNS and HTTPS certificates;
- with `TS_SERVE_MODE=service`, creates a Tailscale Service `svc:<name>` for each `SERVE` name of the enabled modules, tagged `tag:<name>` and with every port it lists, or adds a missing tag or ports to an existing one;
- if `TS_AUTHKEY` in `.env` is blank, creates the OAuth client for container logins (see below) and writes it there;
- tags this machine with its host tag, replacing any other tags it has;
- with a module that serves DNS enabled (`TAILNET_DNS=1`, adguard), adds this machine's Tailscale IP as the first global nameserver and `9.9.9.9` as the fallback, and turns on Override DNS servers; existing nameservers, split DNS and search paths stay;
- publishes its Services (`./stack serve apply`) and approves any that Tailscale still holds for approval.

It lists all of this and asks once (`--yes` skips the question; `--dry-run` only lists). Apart from the machine's own tags, it only adds or turns things on: it never deletes a Service, a port, a key or a rule. Run it again after enabling a module; `./stack serve apply` alone republishes without touching the tailnet.

It needs an admin credential, kept out of `.env` because that file reaches containers. It asks for one, or reads it from the shell:
- **API access token** (recommended): https://login.tailscale.com/admin/settings/keys → section "API access tokens" → Generate access token (not "Generate auth key", whose `tskey-auth-…` keys only add devices), 1 day expiry; it starts `tskey-api-`; `TS_API_KEY`. It acts as you, so it can also tag the Services.
- **OAuth client**: https://login.tailscale.com/admin/settings/oauth, Write on General → DNS, Policy File, Services; Settings → Networking Settings; and, only while `TS_AUTHKEY` is blank, Keys → Auth Keys (with tag `tag:containers`) and Keys → OAuth Keys: a client may only create clients with scopes and tags it has itself ("actor cannot set scopes"). The console may also require Devices → Core → Read and Posture Attributes for the policy. `TS_API_CLIENT_ID` + `TS_API_CLIENT_SECRET`. Tailscale refused to let such a client tag Services (2026-12-08: "requested tags … are invalid or not permitted"), so setup then creates them untagged and says so; a later run with an access token adds the tags.

`TS_SERVE_MODE=port` needs no Services but serves everything on `https://<host>.<tailnet>.ts.net:<port>`, and the public proxy's targets change to match.

**Tailnet policy:** `./stack tailnet policy [--dry-run]` (and `tailnet setup`) **add** to the live policy whatever it lacks of three parts, and never remove or change anything else:
1. [tailnet-policy.hujson](tailnet-policy.hujson): what every server shares (admin access, SSH, container tags, what `tag:public-proxy` may reach: keep that in step with NPM's proxy hosts);
2. `tailnet-policy.local.hujson`, if present: people;
3. the running host's part, generated from its enabled modules: its tag, the tag of each Service it hosts, their auto-approval on its tag, grants for its modules' `NEEDS`, and `autogroup:member` and `autogroup:tagged` access to its modules' `HOST_PORTS`.

New entries are inserted into the live text, so its comments and layout stay. Where a tag or approver exists in both with different values, the live one is kept and listed. It shows the diff and the additions, validates, asks first and saves the previous policy under `~/.local/state/docker-server-stack/`. `tailnet policy` alone needs only General → Policy File → Write. To remove anything, edit the policy in the admin console.

**Moving an existing tailnet to this model** (once; merges can't remove): in the admin console, delete any grant that lets everyone reach everything (`"src": ["*"]` or `["autogroup:member"]` with `"dst": ["*"]`) and the SSH rule that lets every member into `autogroup:tagged`. Then run `./stack tailnet setup` on each server: it retags the machine from `tag:server` (or older tags) to its `tag:host-<hostname>`. Old tags left in `tagOwners` and `autoApprovers` do no harm; delete them when nothing carries them.

**Container logins** (`TS_AUTHKEY` in `.env`): one OAuth client secret for every container that joins the tailnet. `./stack tailnet setup` creates it. The client is tagged `tag:containers`, which owns `tag:exitnode` and `tag:public-proxy`: keys from an OAuth client may carry only its exact tags or tags it owns, so a client tagged with both container tags can't log in a container that asks for one (2026-12-09: "requested tags [tag:public-proxy] are invalid or not permitted"). By hand: create an OAuth client with only Keys → Auth Keys → Write and tag `tag:containers` (push the policy first so the tag exists), then set:
```
TS_AUTHKEY=tskey-client-<id>-<secret>?ephemeral=false&preauthorized=true
```
Each container names its own tag with `--advertise-tags` in its compose file; a new region or module needs no new key; a new container tag needs `tag:containers` among its owners. Keep `ephemeral=false`: ephemeral nodes are deleted after going offline, and clients then lose their exit-node choice. The secret doesn't expire; it can only register nodes with those tags, which the policy restricts. The container image accepts the OAuth secret (`public-proxy`, 2026-12-20).

**Tailnet Lock** is on, so a container node that logs in for the first time is locked out until a trusted node signs it.
`docker exec <tailscale container> tailscale lock status` prints the `tailscale lock sign nodekey:… tlpub:…` command to run on a device whose key is among the trusted signing keys (the server's own key is not one).
Sign once per node: its state folder keeps the node key, so restarts and recreations need no new signature, but a new region, a new container node or a deleted state folder does.

**Other host pieces:**
- The data drive: a mount unit and Docker drop-ins, see [agents/host.md](../agents/host.md) → Storage. Keep it NTFS.
- `/` is mounted with `noatime` to cut down on SD writes.
