# git

[Forgejo](https://forgejo.org): private git hosting with pull requests, branch protection, a package registry and Forgejo Actions (GitHub Actions-compatible CI). Jobs run on a separate runner: see [git-runner](../git-runner).

| | |
|---|---|
| Web | `127.0.0.1:3001`, tailnet `https://git.<tailnet>.ts.net` (`svc:git`) |
| SSH | built-in server on 2222 (LAN), tailnet `git.<tailnet>.ts.net:22` |
| Data | `${CONFIG_PATH}/git/forgejo` (repos, SQLite database, `gitea/conf/app.ini`) |

**Env** (`modules/git/.env`): `FORGEJO_DOMAIN`, `FORGEJO_SSH_PORT`, `FORGEJO_DISABLE_REGISTRATION`. Any other setting can be added in `compose.yaml` as `FORGEJO__<section>__<KEY>`.

**First run:** the install wizard is skipped. Create the admin account:
```sh
docker exec -u git forgejo forgejo admin user create --admin --username <name> --email <email> --random-password
```

**Protecting main:** repository → Settings → Branches → add a rule for `main`: no direct pushes, required status checks (the Actions jobs) and required approvals.

**Mirrors:** each repository can push-mirror to GitHub (Settings → Repository → Mirror settings), so the Pi isn't the only copy.

**Backup:** `./stack dump git` writes `forgejo dump` (repos + database + config) to `${CONFIG_PATH}/_dumps/git/forgejo-dump.tar.gz`.
