# vaultwarden

[Vaultwarden](https://github.com/dani-garcia/vaultwarden), a lightweight server for the Bitwarden apps and browser extensions. Reachable only on the tailnet: the port is bound to `127.0.0.1` and published with `tailscale serve`.

**Env** (`modules/vaultwarden/.env`):
- `VW_DOMAIN`: the HTTPS address, e.g. `https://vault.<tailnet>.ts.net`. Bitwarden clients need HTTPS.
- `VW_ADMIN_TOKEN`: Argon2 hash for `/admin` (see the example file). Empty disables the admin page.
- `VW_SIGNUPS_ALLOWED`: keep `false`; invite users from `/admin`.

**First run:** `./stack up vaultwarden && ./stack serve apply`. Create the users from `/admin`, then point the Bitwarden apps at `VW_DOMAIN` ("self-hosted" server).

**Backup:** `./stack dump vaultwarden` makes a consistent SQLite copy (`vaultwarden backup`) in `${CONFIG_PATH}/_dumps/vaultwarden/db.sqlite3`. The backup must also include `${CONFIG_PATH}/vaultwarden/{attachments,sends,rsa_key*}`. Every Bitwarden client also keeps an offline copy of the vault.
