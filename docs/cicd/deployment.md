# Deployment

This page explains how a version reaches the VPS, how to go back to a previous one, and which commands you can run on the VPS. [Pipelines](pipelines.md) describes each workflow.

`versions.env` records which image of the back, the front and Nginx gets deployed: `BACK_SHA`, `FRONT_SHA` and `INFRA_SHA`. Nothing is deployed until you release a version and deploy its tag.

## How a deployment works

1. Merging to `main` in btg_back or btg_front builds the image `ghcr.io/radjquit/btg/<repository>:<full SHA>`, then opens (or replaces) a PR in btg_infra on `bump/<repository>` that sets `BACK_SHA` or `FRONT_SHA`.
2. Merging a change to `dockerfile` in btg_infra builds `btg_nginx:<full SHA>`, then opens (or replaces) a PR on `bump/nginx` that sets `INFRA_SHA`.
3. Merge the bump PRs you want to deploy. Merging alone does not deploy.
4. In btg_infra, go to Actions → **Release** → **Run workflow** on `main`. It creates the version tag. Tick **Deploy this version once it is released** to deploy it right after.
5. To deploy a version later, go to Actions → **Deploy** → **Run workflow**, keep `main` in **Use workflow from**, and enter the version, for example `v1.1.0`.

The Deploy workflow copies the `compose.yaml`, `versions.env`, `deploy.sh` and `nginx/default.conf` of that version to `/opt/btg` and runs `deploy.sh`. The script pulls the images, runs `docker compose up -d` and waits until the back and the front are healthy, then checks the Nginx config with `nginx -t` and reloads Nginx. Any error fails the run. There is no automatic rollback.

## Go back to a previous version

Run **Deploy** with the previous version, for example `v1.0.2`. The versions are listed in the [releases](https://github.com/Radjquit/btg_infra/releases). No pull request is needed.

- The four files copied to the VPS and the three images go back to what they were in that version.
- `main` doesn't change. Fix the problem there, then release a new version: the next release contains everything that is on `main`.

## Manual commands on the VPS

Run these in `/opt/btg`, as a user who can use Docker (for example `deploy`). They act on the back, the front and Nginx together.

| Command | What it does |
|---|---|
| `./deploy.sh` | Deploys, like the **Deploy** workflow, with the files already in `/opt/btg`. |
| `./deploy.sh stop` | Stops everything. The site stays offline until the next start, even after a VPS reboot. |
| `./deploy.sh start` | Starts the versions listed in `versions.env`, without looking for newer images. Fails if the back or the front isn't healthy in time. |
| `./deploy.sh restart` | Runs `stop`, then `start`. The site is offline for a moment. |
| `./deploy.sh down` | Stops everything and removes the containers and their network. The images and the log files in `/var/log/btg` are kept, but Docker's copy of the logs is lost. `./deploy.sh start` creates the containers again. |

Add `--dry-run` to any of them to see what it would do, without changing anything.

### Other Docker commands

For anything else, use `docker compose`. `compose.yaml` reads the versions of the images in `versions.env`, so each command must name this file. Every command starts like this:

```bash
cd /opt/btg
docker compose --env-file versions.env <command>
```

For example:

```bash
docker compose --env-file versions.env ps                          # state of the three containers
docker compose --env-file versions.env logs -f back_beeteagether   # logs of the back, live
docker compose --env-file versions.env exec nginx nginx -t         # check the Nginx configuration
```

- The containers are named `back_beeteagether`, `front_beeteagether` and `nginx` in these commands, as in `compose.yaml`.
- Without `--env-file versions.env`, the command stops with an error such as `FRONT_SHA is not set`.
- The commands that don't read `compose.yaml`, such as `docker ps`, don't need it.
