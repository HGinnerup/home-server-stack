# core

Host helpers every other module relies on.

| Service | What it does | Access |
|---|---|---|
| autoheal | Restarts any container whose healthcheck turns `unhealthy` (every 5 s). Docker alone never does this. | none |
| portainer | Web UI for containers, logs and stacks. | `https://<host>:9443`, tailnet `svc:portainer` |

No `.env` of its own. Portainer keeps its settings in the `portainer_data` volume, which survives recreating the container.

**Migrating from the old `docker run` containers:** `docker rm -f portainer autoheal-stack-autoheal-1`, then `./stack up core`. The volume is reused.

**Debugging:** stop autoheal first (`docker stop autoheal-stack-autoheal-1`), because its restarts erase the state you are looking at. Start it again afterwards.
