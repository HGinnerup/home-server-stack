#!/bin/bash

CURRENT_PORT="$1"

echo "[DDNS] Starting update script for port $CURRENT_PORT..."

TARGET_PORT="443"

# 1. Clear any previously injected custom rules to prevent duplicates
iptables -t nat -D PREROUTING -i wg0 -p tcp --dport "$CURRENT_PORT" -j DNAT --to-destination 127.0.0.1:$TARGET_PORT 2>/dev/null
iptables -t nat -D PREROUTING -i wg0 -p udp --dport "$CURRENT_PORT" -j DNAT --to-destination 127.0.0.1:$TARGET_PORT 2>/dev/null

# 2. Apply DNAT to force the external VPN port to hit localhost internally
iptables -t nat -A PREROUTING -i wg0 -p tcp --dport "$CURRENT_PORT" -j DNAT --to-destination 127.0.0.1:$TARGET_PORT
iptables -t nat -A PREROUTING -i wg0 -p udp --dport "$CURRENT_PORT" -j DNAT --to-destination 127.0.0.1:$TARGET_PORT


echo "LAN Rerouting Rules Applied Successfully!"


# 2. Grab local interface IP safely using BusyBox-compatible awk
CURRENT_IP=$(wg show wg0 endpoints | awk "{print \$2}" | cut -d: -f1)
echo "[DDNS] Public VPN IP: $CURRENT_IP"

# 3. Construct the single bulk JSON payload
JSON_PAYLOAD=$(cat <<EOF
[
    {"subname": "", "type": "A", "ttl": 60, "records": ["$CURRENT_IP"]},
    {"subname": "", "type": "HTTPS", "ttl": 60, "records": ["1 $DYNDNS_DESEC_DOMAIN. port=${CURRENT_PORT}"]}
]
EOF
)

# 4. Retry loop for deSEC API stability
RETRY_COUNT=0
MAX_RETRIES=5
SUCCESS=0

while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    RESPONSE=$(curl -X PUT https://desec.io/api/v1/domains/$DYNDNS_DESEC_DOMAIN/rrsets/ \
        --header "Authorization: Token $DYNDNS_DESEC_TOKEN" \
        --header "Content-Type: application/json" \
        --data "$JSON_PAYLOAD" \
        -sS -w "%{http_code}"
        )
        #-s -w "%{http_code}") # -o /dev/null)

    HTTP_CODE="${RESPONSE:${#RESPONSE}-3}"

    if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "201" ]; then
        echo "[DDNS] deSEC API updated successfully! (HTTP $RESPONSE)"
        SUCCESS=1
        break
    else
        RETRY_COUNT=$((RETRY_COUNT + 1))
        echo "$RESPONSE"
        echo "[DDNS] deSEC API failed with HTTP $HTTP_CODE. Retry $RETRY_COUNT/$MAX_RETRIES in 10s..."
        sleep 10
    fi
done

# 5. The Kill Switch
if [ $SUCCESS -eq 0 ]; then
    echo "[DDNS] ERROR: Failed to update deSEC after $MAX_RETRIES attempts."
    echo "[DDNS] Sleeping for 5 minutes before restarting to protect PIA credentials from rate-limits..."
    sleep 300
    echo "[DDNS] Cooldown complete. Killing container now..."
    kill -15 1
fi