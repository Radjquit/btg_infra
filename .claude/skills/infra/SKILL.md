---
name: infra
description: Rules for changing the BeeTeaGether infrastructure - Docker Compose, Nginx, the Nginx image, deploy.sh and versions.env in btg_infra. Use for anything that runs on or reaches the VPS.
---

# Change the infrastructure

Read `docs/INSTALL.md` for the VPS and the deployment, and `docs/PIPELINES.md` for the release.

## Production

- Everything here ends up on the production VPS. There is no test environment.
- Never connect to the VPS, and never run Release or Deploy. Give the developer the command or the menu instead.
- If a change needs a manual step on the VPS, write it in `docs/INSTALL.md` and at the top of the pull request.

## Rules

- `versions.env` is changed by the bump pull requests, not by hand.
- Only Nginx publishes ports. The back and the front stay reachable only inside the Docker network.
- Containers don't run as root. Nginx runs as user 101, which must be able to read the TLS key and write the logs.
- Each service has a health check: the deployment waits for the back and the front to be healthy.
- `nginx/default.conf` is mounted, not copied in the image: a change there needs a deployment, not a new image.
- Any change to the `dockerfile`, even a comment, builds and publishes a new Nginx image when it is merged.
- Never commit a certificate, a key or a password.

## Check the change

```bash
docker compose --env-file versions.env config --quiet
bash -n deploy.sh
./deploy.sh --dry-run
```

Nginx itself checks its configuration during the deployment (`nginx -t`) and keeps the old one if the new one is wrong.
