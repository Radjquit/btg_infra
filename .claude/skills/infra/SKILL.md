---
name: infra
description: Rules for changing the BTG infrastructure - Docker Compose, Nginx, the Nginx image, deploy.sh and versions.env in btg_infra. Use for anything that runs on or reaches the VPS.
---

# Change the infrastructure

Read `docs/vps/installation.md` and `docs/vps/file-architecture.md` for the VPS, `docs/cicd/deployment.md` for the deployment, and `docs/cicd/pipelines.md` for the release.

## Production

- Everything here ends up on the production VPS. There is no test environment.
- Never connect to the VPS, and never run Release or Deploy. Give the developer the command or the menu instead.
- If a change needs a manual step on the VPS, write it in `docs/vps/installation.md` and at the top of the pull request.

## Rules

- `versions.env` is changed by the bump pull requests, not by hand.
- Only Nginx publishes ports. The back and the front stay reachable only inside the Docker network.
- Containers don't run as root. Nginx runs as user 101, which must be able to read the TLS key and write the logs.
- The back and the front have a health check. Nginx starts only when both are healthy, and the deployment fails if they aren't in time.
- `nginx/default.conf` is mounted, not copied in the image: a change there needs a deployment, not a new image.
- Any change to the `dockerfile`, even a comment, builds and publishes a new Nginx image when it is merged.
- If a change adds, moves or removes a file or a folder of the VPS, or a mount, update `docs/vps/file-architecture.md`.
- Never commit a certificate, a key or a password.

## Check the change

```bash
docker compose --env-file versions.env config --quiet
bash -n deploy.sh
./deploy.sh --dry-run
```

None of this checks `nginx/default.conf`. The deployment does (`nginx -t`), but only once the file is on the VPS: if it is wrong, the running Nginx keeps its old configuration, but can't restart. Review each change to that file with care, and tell the developer that it wasn't tested.
