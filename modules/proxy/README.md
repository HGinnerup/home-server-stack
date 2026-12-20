# proxy

The only way in from the internet. Nginx Proxy Manager (NPM) runs inside a dedicated PIA tunnel, so the home IP is never exposed. NPM reaches the services it publishes over the tailnet, like any other client.

| Service | Role |
|---|---|
| `gluetun-nginx` | PIA WireGuard gateway with port forwarding. Publishes 80/443/81 on the LAN. |
| `ts-public-proxy` | Tailscale in the gateway's namespace: tailnet node `public-proxy`, optionally an exit node. |
| `nginx` | Nginx Proxy Manager. Admin UI on port 81, tailnet `svc:npm`. |

**How it works:** when PIA assigns a forwarded port, [pia-port-forward.sh](pia-port-forward.sh) DNATs it to `127.0.0.1:443` and writes the tunnel IP and port to deSEC (A + `HTTPS port=` records). If deSEC fails five times, the script waits 5 minutes and kills the gateway so it reconnects.

**Proxy hosts** point at tailnet service names on port 80, e.g. `http://photos.<tailnet>.ts.net`; the policy also allows the app's own port and 443. Every service also listens on its app's usual ports on the tailnet (`SERVE` in its `module.conf`). Use the full name: nginx resolves upstreams with its own resolver, which ignores DNS search domains. The gateway resolves through MagicDNS (`100.100.100.100`) and falls back to `PROXY_FALLBACK_DNS` while Tailscale is down. The tailnet policy decides what `public-proxy` may reach: [host/tailnet-policy.hujson](../../host/tailnet-policy.hujson) explains where the grants for `tag:public-proxy` go: only the services meant to be public.

**Exit node (optional):** `PROXY_EXIT_NODE=1` makes `public-proxy` an exit node through this tunnel, sharing the PIA connection instead of running another exitnode region. [lib/exit-forward.sh](../../lib/exit-forward.sh) drops any tailnet traffic that would leave around `wg0`; this matters here because this gateway runs without the PIA firewall. Trade-off: your browsing then comes from the IP your domain points to, so the two can be linked. Use the exitnode module for browsing that shouldn't be linked to the public site.

**Env** (`modules/proxy/.env`): `PIA_REGION_NGINX`, `DYNDNS_DESEC_DOMAIN`, `DYNDNS_DESEC_TOKEN`, `PROXY_EXIT_NODE`, `PROXY_FALLBACK_DNS`. Shared: PIA credentials, `TS_AUTHKEY` (the sidecar joins as `tag:public-proxy`), `CONFIG_PATH`, `LAN_SUBNET`.

**Check:**
- `docker logs gluetun-nginx 2>&1 | grep DDNS | tail` should show `updated successfully`. Logs from before 2026-11-22 can contain the deSEC token; redact them before sharing.
- `docker exec ts-public-proxy tailscale ping photos.<tailnet>.ts.net` should report a direct path, not DERP.
- `docker exec nginx curl -sI http://photos.<tailnet>.ts.net:2283` should answer.

**Untested on the Pi (2026-12-07):** MagicDNS from NPM and the exit-node drop rule. The sidecar runs inside the PIA namespace since 2026-12-20; its first login must be signed under Tailnet Lock (host/README.md → Tailnet Lock). Inbound HTTPS through a PIA forwarded port is not confirmed from outside the LAN either. Keep anything sensitive (Vaultwarden, Portainer, Forgejo) off NPM.
