# git-runner

Runs [Forgejo Actions](https://forgejo.org/docs/latest/user/actions/) jobs (build, test, lint) for the [git](../git) module. Workflows go in `.forgejo/workflows/*.yml` and use GitHub Actions syntax.

It can run on the Pi or on any faster machine with Docker. Compiling on the Pi is slow and competes with the other services for its 4 GB of RAM. To run it on another machine, clone this repo there and run `./stack init && ./stack enable git-runner`. On that machine only `BASE_PATH`/`CONFIG_PATH` and `PUID/PGID` in the root `.env` matter.

| Service | Role |
|---|---|
| `forgejo-runner-dind` | Docker-in-Docker daemon; job containers run here, isolated from the host's Docker |
| `forgejo-runner` | takes jobs from Forgejo; state in `${CONFIG_PATH}/git-runner/forgejo-runner` |

**Register once:**
1. In Forgejo: Site administration → Actions → Runners → Create new runner, and copy the token.
2. Put `FORGEJO_URL` and `RUNNER_TOKEN` in `modules/git-runner/.env` (the machine must be on the tailnet to reach a `ts.net` URL).
3. `./stack compose git-runner run --rm register`, then `./stack up git-runner`.

The runner waits, logging "not registered yet", until `.runner` exists. On the first start it writes a default `config.yml` you can tune (capacity, timeouts).

**Labels:** `RUNNER_LABELS` maps `runs-on:` names to images. To change them later, edit `.runner` or register again.
