# exitnode

Tailscale exit nodes whose traffic leaves through PIA. Picking `pia-<region>` as the exit node on a phone or laptop gives VPN egress anywhere on the tailnet, with no PIA app on the device.

Each region in `EXITNODE_REGIONS` runs as its own compose project, `stack-exitnode-<region>`, with two containers:
- `pia-exit-<region>`: PIA gateway; [lib/exit-forward.sh](../../lib/exit-forward.sh) forwards traffic from `tailscale0` out through `wg0` and drops anything that would leave another way, so the home IP can't leak while the tunnel reconnects.
- `ts-exit-<region>`: Tailscale in the gateway's network namespace, advertising itself as an exit node.

The proxy module can also act as an exit node on its own tunnel (`PROXY_EXIT_NODE`); see its README for the trade-off.

**Env** (`modules/exitnode/.env`): `EXITNODE_REGIONS`. Shared: PIA credentials, `TS_AUTHKEY` (the nodes join as `tag:exitnode`), `LAN_SUBNET`.

**Tailscale setup:** the OAuth client secret in `TS_AUTHKEY` and the policy that auto-approves `tag:exitnode` as exit nodes: see [host/README.md](../../host/README.md).

**Check:** on a client, `tailscale set --exit-node=pia-<region>`, then `curl ifconfig.me` should show a PIA address.

**Untested on the Pi:** forwarding through the PIA firewall, and throughput. Tailscale's own traffic also goes through PIA, so direct connections may fall back to DERP relays. If forwarding fails, check `iptables -S FORWARD` and `iptables -t mangle -S FORWARD` inside `pia-exit-<region>`.
