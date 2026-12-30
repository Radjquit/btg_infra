# Installation

This guide explains how to prepare the VPS and configure the GitHub repositories for the semi-automatic deployment pipeline (btg_infra #2).

How it works:

- Each application repository publishes its image to `ghcr.io/radjquit/btg/<image>`, tagged with the full commit SHA.
- `versions.env` in this repository records which SHA of each image gets deployed: `BACK_SHA`, `FRONT_SHA`, `INFRA_SHA`.
- New SHAs arrive as bump PRs on `bump/btg_back`, `bump/btg_front` and `bump/nginx`. Nothing is deployed until you release a version and deploy its tag.

[PIPELINES.md](PIPELINES.md) describes the pipelines and what starts them.

## 1. Prepare the VPS

Requirements: Docker Engine with the Docker Compose v2 plugin (`docker compose version` must work), and SSH access with `sudo`.

### 1.1 Deploy user

Create a dedicated user, and let it use Docker:

```bash
sudo adduser --disabled-password --gecos "" deploy
sudo usermod -aG docker deploy
```

> Membership of the `docker` group is equivalent to root access on the host. Use this user for deployments only.

### 1.2 Deployment folder

The Deploy workflow copies its files to `/opt/btg` (with the Nginx config in `/opt/btg/nginx/`) and runs `deploy.sh` there:

```bash
sudo mkdir -p /opt/btg/nginx
sudo chown -R deploy:deploy /opt/btg
```

### 1.3 TLS certificates

`compose.yaml` mounts `/etc/nginx/certificates` read-only into the Nginx container, as `/certificates`. `nginx/default.conf` expects these two files:

```text
/etc/nginx/certificates/radjquit.com.crt
/etc/nginx/certificates/radjquit.com.key
```

Nginx doesn't run as root in its container, but as user 101. Let this user read the private key, and nobody else besides root:

```bash
sudo chown root:101 /etc/nginx/certificates/radjquit.com.key
sudo chmod 640 /etc/nginx/certificates/radjquit.com.key
```

Then check it. This must print `OK`:

```bash
sudo setpriv --reuid=101 --regid=101 --clear-groups test -r /etc/nginx/certificates/radjquit.com.key && echo OK
```

> Without this, Nginx doesn't start and the site is offline. Do it again each time you replace the key.

### 1.4 Nginx logs

Nginx writes its access and error logs to `/var/log/btg/nginx` on the VPS. logrotate starts a new file every day, compresses the older ones and deletes them after 10 days. Do this once, by hand, on the VPS.

#### Create the log folder

```bash
sudo mkdir -p /var/log/btg/nginx
sudo chown -R 101:101 /var/log/btg/nginx
sudo chmod 755 /var/log/btg/nginx
```

User 101 is the one that runs Nginx in its container. Without the `chown`, Nginx can't write its logs and doesn't start.

#### Install the logrotate configuration

Install logrotate if `logrotate --version` doesn't work (`sudo apt install logrotate` on Debian or Ubuntu), then create the configuration:

```bash
sudo tee /etc/logrotate.d/btg-nginx > /dev/null <<'EOF'
/var/log/btg/nginx/*.log {
    daily
    rotate 10
    compress
    delaycompress
    missingok
    sharedscripts
    postrotate
        # Nginx keeps running and switches to the new files.
        cd /opt/btg && docker compose --env-file versions.env exec -T nginx nginx -s reopen
    endscript
}
EOF
```

#### Check the rotation

Once Nginx is running (after the first deployment), check the configuration without changing anything, then force one rotation:

```bash
sudo logrotate --debug /etc/logrotate.d/btg-nginx
sudo logrotate --force /etc/logrotate.d/btg-nginx
ls -l /var/log/btg/nginx
```

`access.log.1` and `error.log.1` must exist. Open the site, then check that the new request is in `access.log`.

logrotate runs by itself every day. On a system with systemd, `systemctl list-timers logrotate.timer` shows the next run.

#### Read the logs

```bash
tail -f /var/log/btg/nginx/access.log         # today, live
less /var/log/btg/nginx/access.log.1          # previous file, not compressed yet
zless /var/log/btg/nginx/access.log.2.gz      # older files, compressed
zgrep " 500 " /var/log/btg/nginx/access.log*  # search in all files, compressed or not
```

The most recent logs are also available from Docker, in `/opt/btg`. Docker keeps its own copy, limited to 3 files of 10 MB and lost when the container is recreated:

```bash
docker compose --env-file versions.env logs nginx
```

### 1.5 Back and front logs

The back and the front write their logs to `/var/log/btg/back` and `/var/log/btg/front` on the VPS. Each application starts a new file every day, compresses the older ones and keeps 10 days: logrotate isn't used here. The days change at midnight UTC.

#### Create the log folders

Do this once, by hand, on the VPS, before you deploy a version that writes these files:

```bash
sudo mkdir -p /var/log/btg/back /var/log/btg/front
sudo chown -R 10001:10001 /var/log/btg/back
sudo chown -R 1000:1000 /var/log/btg/front
sudo chmod 755 /var/log/btg/back /var/log/btg/front
```

Users 10001 and 1000 are the ones that run the back and the front in their containers. As for Nginx, only they can write the logs, and every user of the VPS can read them.

#### Check the log files

After the deployment, `back.log` and `front.log` must exist and contain the start of each application:

```bash
head /var/log/btg/back/back.log /var/log/btg/front/front.log
```

If a folder is missing or not writable, the application still starts, but only logs to the console. Create the folders as above, then run `./deploy.sh restart` in `/opt/btg`.

#### Read the log files

```bash
tail -f /var/log/btg/back/back.log                 # today, live
zless /var/log/btg/back/back.log.2026-12-29.0.gz   # an older day, compressed
zgrep "ERROR" /var/log/btg/back/back.log*          # search in all files, compressed or not
```

The front uses the same names, with `front` instead of `back`. Its folder also contains `front.log.txt`, the list of old files that it uses to delete them: don't remove it. The back also starts a new file when the current one reaches 10 MB: the number before `.gz` then goes up.

As for Nginx, `docker compose --env-file versions.env logs` shows the most recent logs.

#### Change the log level for a while

The back and the front write the messages of level `info` and above. To see more, or less, choose `debug`, `info`, `warn` or `error` in `/opt/btg`, without a new release:

```bash
BACK_LOG_LEVEL=debug ./deploy.sh start    # the back
FRONT_LOG_LEVEL=debug ./deploy.sh start   # the front
```

To change both, write the two variables on the same line. To go back to `info`, run `./deploy.sh start` without them. The next deployment does it too.

- Each change recreates the container: the application is unavailable for a few seconds, and Docker's copy of its logs is lost. The log files are kept.
- Don't leave `debug` on. It writes much more, and can include details of the requests, which every user of the VPS can read.
- With an unknown level, the back doesn't start. The front uses `info`.

## 2. SSH access for the Deploy workflow

### 2.1 Key pair

On your own machine, not on the VPS, create a key pair with no passphrase, used only for deployments:

```bash
ssh-keygen -t ed25519 -f btg_deploy -N "" -C "btg deploy"
```

Install the public key for the deploy user on the VPS:

```bash
sudo install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
cat btg_deploy.pub | sudo tee -a /home/deploy/.ssh/authorized_keys
sudo chown deploy:deploy /home/deploy/.ssh/authorized_keys
sudo chmod 600 /home/deploy/.ssh/authorized_keys
```

The content of the private key file `btg_deploy` becomes the `VPS_SSH_KEY` secret. Delete the local copy once the secret is stored.

### 2.2 Host key (`VPS_KNOWN_HOSTS`)

The VPS proves its identity with its SSH host key. A GitHub runner starts with an empty `known_hosts` file and nobody can answer the "Are you sure you want to continue connecting?" question for it. So you store the real host key as the `VPS_KNOWN_HOSTS` secret, and the Deploy workflow refuses to connect to any server that presents another key. This protects against someone posing as your VPS (man-in-the-middle).

The secret is a single line in this form:

```text
[<vps-host>]:<vps-port> ssh-ed25519 AAAAC3Nza...
```

`<vps-host>` must be written exactly as in `VPS_HOST` (same IP, or same name), and `<vps-port>` must be equal to `VPS_PORT`. SSH looks the server up under that exact `[host]:port` entry.

#### Recommended: read the key on the VPS

In a session on the VPS that you already trust (your usual SSH login, or your hosting provider's web console), run:

```bash
cat /etc/ssh/ssh_host_ed25519_key.pub
```

It prints `ssh-ed25519 AAAAC3Nza... root@<name>`. Build the secret from it: `[<vps-host>]:<vps-port>`, a space, then the first two fields (`ssh-ed25519 AAAAC3Nza...`). Leave out the trailing `root@<name>` comment.

The key comes straight from the server, with no network scan, so there is nothing else to check.

#### Alternative: scan from your machine

From a trusted machine with a recent OpenSSH, run:

```bash
ssh-keyscan -p <vps-port> -t ed25519 <vps-host>
```

It prints the line to store, already in the `[<vps-host>]:<vps-port> ssh-ed25519 ...` form. The scan goes over the network, so compare its fingerprint with the one on the VPS:

```bash
ssh-keygen -lf <(ssh-keyscan -p <vps-port> -t ed25519 <vps-host> 2>/dev/null)   # from your machine (bash)
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub                          # on the VPS
```

The `SHA256:...` values must be identical. If they differ, stop: you scanned the wrong host or port, or something sits between you and the server.

#### Check the access

```bash
ssh -i btg_deploy -p <vps-port> deploy@<vps-host> docker compose version
```

#### When the host key changes

The host key changes when the VPS is reinstalled or its SSH host keys are regenerated. The `[host]:port` entry also changes when you move to another server, IP, host name or SSH port. Deploys then fail with `Host key verification failed`. That is the protection working, not a bug: redo the steps above, and update `VPS_KNOWN_HOSTS` (and `VPS_HOST` or `VPS_PORT` if they changed).

## 3. GitHub App for the bump PRs

The bump PRs into btg_infra are opened by a GitHub App, not by a personal token. The Release workflow uses the same app to create the version tags.

1. Go to GitHub → Settings → Developer settings → GitHub Apps → **New GitHub App**.
2. Give it a name (for example `btg-bump`) and any homepage URL. Under **Webhook**, untick **Active**.
3. Under **Repository permissions**, set **Contents** to Read and write and **Pull requests** to Read and write. Metadata: read-only is added automatically.
4. Under **Where can this GitHub App be installed?**, choose **Only on this account**, then create the app.
5. On the app page, note the **Client ID**, then **Generate a private key**. A `.pem` file is downloaded.
6. Click **Install App**, choose **Only select repositories**, and select **btg_infra** only.

Store the Client ID as `BUMP_APP_CLIENT_ID` and the content of the `.pem` file as `BUMP_APP_PRIVATE_KEY`, in the three repositories (see section 5). Delete the local `.pem` afterwards.

### 3.1 Protect the version tags

A tag that starts with `v` must only come from the Release workflow. A tag ruleset blocks these tags for everyone, administrators included, and lets the app through:

1. In btg_infra, go to Settings → Rules → **Rulesets** → **New ruleset** → **New tag ruleset**.
2. Name it `Version tags`, and set **Enforcement status** to **Active**.
3. Under **Bypass list**, add only the GitHub App (for example `btg-bump`), with **Always allow**.
4. Under **Target tags**, choose **Add target** → **Include by pattern**, and enter `v*`.
5. Select **Restrict creations**, **Restrict updates** and **Restrict deletions**, then create the ruleset.

Tags that don't start with `v` can still be created by hand.

## 4. Token for the board

The Release workflow links the tickets to their version and cleans the board. The default token of a workflow can't access a board, so it needs a personal access token.

1. Go to GitHub → Settings → Developer settings → Personal access tokens → **Tokens (classic)** → **Generate new token (classic)**.
2. Give it a name (for example `btg-board`) and an expiration date.
3. Select only the scopes **public_repo** (under **repo**) and **project**.
4. Generate the token, and store it as `BOARD_TOKEN` in btg_infra (see section 5).

This token can write to all your public repositories: store it nowhere else. When it expires, the Release workflow stops before releasing anything. Generate a new one and update `BOARD_TOKEN`.

## 5. Secrets

### 5.1 The `production` environment

The VPS secrets are stored in a GitHub environment, so that only a job that uses it, in a run on `main`, can read them:

1. In btg_infra, go to Settings → **Environments** → **New environment**, and name it `production`.
2. Under **Deployment branches and tags**, choose **Selected branches and tags**, then add a rule for the **branch** `main`. Add no tag: the Deploy workflow always runs from `main`, even when it deploys a tag.
3. Under **Environment secrets**, add the secrets below. Don't store them as repository secrets too: every branch can read those.

| Secret | Content | Used by |
|---|---|---|
| `VPS_HOST` | VPS host name or IP | `deploy.yml` |
| `VPS_USER` | `deploy` | `deploy.yml` |
| `VPS_PORT` | SSH port of the VPS (required: the Deploy workflow fails if it is not set) | `deploy.yml` |
| `VPS_SSH_KEY` | Private key `btg_deploy` (section 2.1) | `deploy.yml` |
| `VPS_KNOWN_HOSTS` | `ssh-keyscan` output line (section 2.2) | `deploy.yml` |

### 5.2 Repository secrets and variables

Add these under Settings → Secrets and variables → Actions → **Secrets**.

| Repository | Secret | Content | Used by |
|---|---|---|---|
| btg_infra | `BUMP_APP_CLIENT_ID` | GitHub App Client ID (section 3) | `pipeline.yml`, `release.yml` |
| btg_infra | `BUMP_APP_PRIVATE_KEY` | GitHub App private key (section 3) | `pipeline.yml`, `release.yml` |
| btg_infra | `BOARD_TOKEN` | Personal access token (section 4) | `release.yml` |
| btg_back | `BUMP_APP_CLIENT_ID` | Same GitHub App Client ID | `pipeline.yml` |
| btg_back | `BUMP_APP_PRIVATE_KEY` | Same GitHub App private key | `pipeline.yml` |
| btg_front | `BUMP_APP_CLIENT_ID` | Same GitHub App Client ID | `pipeline.yml` |
| btg_front | `BUMP_APP_PRIVATE_KEY` | Same GitHub App private key | `pipeline.yml` |

Add this under Settings → Secrets and variables → Actions → **Variables**:

| Repository | Variable | Content | Used by |
|---|---|---|---|
| btg_back | `PACKAGE_ADDRESS` | Already set | `pipeline.yml` |
| btg_front | `PACKAGE_ADDRESS` | Already set | `pipeline.yml` |

## 6. SonarQube Cloud

Each repository is analysed by the `sonar` job of its `pipeline.yml`. btg_infra uses organization `radjquit` and project key `Radjquit_btg_docker_nginx`, set in `sonar-project.properties`.

1. In SonarQube Cloud, open the project → Administration → **Analysis Method**, and turn off **Automatic Analysis**. Otherwise the CI analysis is refused.
2. In the `radjquit` organization, go to Administration → Organization settings → **Analysis**, and turn on **Enable secretless analysis for GitHub Actions**. It applies to every project linked to a GitHub repository.

There is no token to store: each run signs in through GitHub and gets a token that is valid for 30 minutes, for its own project only.

In btg_infra, the analysis runs on every PR and every push to `main`, except when only `versions.env` changes (SHA bumps).

## 7. How a deployment works

1. Merging to `main` in btg_back or btg_front builds the image `ghcr.io/radjquit/btg/<repository>:<full SHA>`, then opens (or replaces) a PR in btg_infra on `bump/<repository>` that sets `BACK_SHA` or `FRONT_SHA`.
2. Merging a change to `dockerfile` in btg_infra builds `btg_nginx:<full SHA>`, then opens (or replaces) a PR on `bump/nginx` that sets `INFRA_SHA`.
3. Merge the bump PRs you want to deploy. Merging alone does not deploy.
4. In btg_infra, go to Actions → **Release** → **Run workflow** on `main`. It creates the version tag. Tick **Deploy this version once it is released** to deploy it right after.
5. To deploy a version later, go to Actions → **Deploy** → **Run workflow**, keep `main` in **Use workflow from**, and enter the version, for example `v1.1.0`.

The Deploy workflow copies the `compose.yaml`, `versions.env`, `deploy.sh` and `nginx/default.conf` of that version to `/opt/btg` and runs `deploy.sh`. The script pulls the images, runs `docker compose up -d` and waits until the back and the front are healthy, then checks the Nginx config with `nginx -t` and reloads Nginx. Any error fails the run. There is no automatic rollback.

### Go back to a previous version

Run **Deploy** with the previous version, for example `v1.0.2`. The versions are listed in the [releases](https://github.com/Radjquit/btg_infra/releases). No pull request is needed.

- The four files copied to the VPS and the three images go back to what they were in that version.
- `main` doesn't change. Fix the problem there, then release a new version: the next release contains everything that is on `main`.
- Don't go back to `v1.0.0`: it publishes the back and front ports on the VPS (#40).

### Manual commands on the VPS

Run these in `/opt/btg`, as a user who can use Docker (for example `deploy`). They act on the back, the front and Nginx together.

| Command | What it does |
|---|---|
| `./deploy.sh` | Deploys, like the **Deploy** workflow, with the files already in `/opt/btg`. |
| `./deploy.sh stop` | Stops everything. The site stays offline until the next start, even after a VPS reboot. |
| `./deploy.sh start` | Starts the versions listed in `versions.env`, without looking for newer images. Fails if the back or the front isn't healthy in time. |
| `./deploy.sh restart` | Runs `stop`, then `start`. The site is offline for a moment. |
| `./deploy.sh down` | Stops everything and removes the containers and their network. The images and the log files in `/var/log/btg` are kept, but Docker's copy of the logs is lost. `./deploy.sh start` creates the containers again. |

Add `--dry-run` to any of them to see what it would do, without changing anything.

### Open Swagger in production

Open `https://radjquit.com/api/swagger-ui/index.html`. Authentication is needed.

## 8. First deployment checklist

- [ ] Sections 1 to 6 are done.
- [ ] `versions.env` on `main` no longer holds placeholder SHAs (`0000…`). Merge the first bump PR of each image first.
- [ ] The certificates are in `/etc/nginx/certificates`, and user 101 can read the key (section 1.3).
- [ ] The Nginx log folder belongs to user 101, and the logrotate configuration is installed (section 1.4).
- [ ] The log folders of the back and the front exist and belong to users 10001 and 1000 (section 1.5).
- [ ] Run **Release** with the deployment box ticked, then check `docker compose --env-file versions.env ps` in `/opt/btg`.
