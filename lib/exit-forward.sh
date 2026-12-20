#!/bin/sh
# POST_UP hook for a PIA gateway whose namespace hosts a Tailscale exit node.
# Tailnet clients' traffic may leave only through wg0: anything from tailscale0 that would leave
# another way (eth0 while the tunnel is down or reconnecting) is dropped, so the home IP never leaks.
# The drop is in the mangle table because Tailscale's own ts-forward chain, at the top of
# filter/FORWARD, accepts all traffic from tailscale0 before later filter rules are reached.
# Exit-node forwarding itself also needs net.ipv4.ip_forward=1 on the gateway.
for ipt in iptables ip6tables; do
  command -v "$ipt" >/dev/null 2>&1 || continue
  "$ipt" -t mangle -C FORWARD -i tailscale0 ! -o wg0 -j DROP 2>/dev/null ||
    "$ipt" -t mangle -A FORWARD -i tailscale0 ! -o wg0 -j DROP
done
# For setups where Tailscale does not manage netfilter: allow the tunnel path explicitly.
iptables -C FORWARD -i tailscale0 -o wg0 -j ACCEPT 2>/dev/null ||
  iptables -I FORWARD -i tailscale0 -o wg0 -j ACCEPT
iptables -C FORWARD -i wg0 -o tailscale0 -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null ||
  iptables -I FORWARD -i wg0 -o tailscale0 -m state --state RELATED,ESTABLISHED -j ACCEPT
