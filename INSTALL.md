# Installation

This guide explains how to prepare the VPS and configure the GitHub repositories for the semi-automatic deployment pipeline (btg_infra #2).

How it works:

- Each application repository publishes its image to `ghcr.io/radjquit/btg/<image>`, tagged with the full commit SHA.
- `versions.env` in this repository records which SHA of each image gets deployed: `BACK_SHA`, `FRONT_SHA`, `INFRA_SHA`.
- New SHAs arrive as bump PRs on `bump/btg_back` and `bump/nginx`. Nothing is deployed until you run the **Deploy** workflow by hand.

## 1. Prepare the VPS

Requirements: Docker Engine with the Docker Compose v2 plugin (`docker compose version` must work), and SSH access with `sudo`.

The VPS's SSH server does not listen on the default port 22. Note its port: the workflow reads it from the `VPS_PORT` repository variable (section 4).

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

The workflow only connects if the VPS presents the expected host key. From a trusted machine, run:

```bash
ssh-keyscan -p <vps-port> -t ed25519 <vps-host>
```

Check that the fingerprint matches the one shown on the VPS itself:

```bash
ssh-keygen -lf <(ssh-keyscan -p <vps-port> -t ed25519 <vps-host> 2>/dev/null)   # from your machine
sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub             # on the VPS
```

If they match, the `ssh-keyscan` output line becomes the `VPS_KNOWN_HOSTS` secret. On a non-default port the line starts with `[<vps-host>]:<vps-port>`; keep it exactly as printed. Use the same host name or IP as in `VPS_HOST`, and the same port as in `VPS_PORT`.

You can check the access with `ssh -i btg_deploy -p <vps-port> deploy@<vps-host> docker compose version`.

## 3. GitHub App for the bump PRs

The bump PRs into btg_infra are opened by a GitHub App, not by a personal token.

1. Go to GitHub → Settings → Developer settings → GitHub Apps → **New GitHub App**.
2. Give it a name (for example `btg-bump`) and any homepage URL. Under **Webhook**, untick **Active**.
3. Under **Repository permissions**, set **Contents** to Read and write and **Pull requests** to Read and write. Metadata: read-only is added automatically.
4. Under **Where can this GitHub App be installed?**, choose **Only on this account**, then create the app.
5. On the app page, note the **Client ID**, then **Generate a private key**. A `.pem` file is downloaded.
6. Click **Install App**, choose **Only select repositories**, and select **btg_infra** only.

Store the Client ID as `BUMP_APP_CLIENT_ID` and the content of the `.pem` file as `BUMP_APP_PRIVATE_KEY`, in both repositories (see section 4). Delete the local `.pem` afterwards.

## 4. Repository secrets

Add these under Settings → Secrets and variables → Actions → **Secrets**.

| Repository | Secret | Content | Used by |
|---|---|---|---|
| btg_infra | `VPS_HOST` | VPS host name or IP | `deploy.yml` |
| btg_infra | `VPS_USER` | `deploy` | `deploy.yml` |
| btg_infra | `VPS_SSH_KEY` | Private key `btg_deploy` (section 2.1) | `deploy.yml` |
| btg_infra | `VPS_KNOWN_HOSTS` | `ssh-keyscan` output line (section 2.2) | `deploy.yml` |
| btg_infra | `BUMP_APP_CLIENT_ID` | GitHub App Client ID (section 3) | `nginx-image.yml` → `bump-versions.yml` |
| btg_infra | `BUMP_APP_PRIVATE_KEY` | GitHub App private key (section 3) | `nginx-image.yml` → `bump-versions.yml` |
| btg_infra | `SONAR_TOKEN` | SonarQube Cloud token (section 5) | `nginx-image.yml` |
| btg_back | `BUMP_APP_CLIENT_ID` | Same GitHub App Client ID | `bump-infra.yml` → `bump-versions.yml` |
| btg_back | `BUMP_APP_PRIVATE_KEY` | Same GitHub App private key | `bump-infra.yml` → `bump-versions.yml` |
| btg_back | `SONAR_TOKEN` | Already set | `pipeline.yml` |

Add this under Settings → Secrets and variables → Actions → **Variables**:

| Repository | Variable | Content | Used by |
|---|---|---|---|
| btg_infra | `VPS_PORT` | SSH port of the VPS (required: the Deploy workflow fails if it is not set) | `deploy.yml` |
| btg_back | `PACKAGE_ADDRESS` | Already set | `pipeline.yml` |

## 5. SonarQube Cloud for btg_infra

btg_infra is analysed by the `sonar` job of `nginx-image.yml`. It uses organization `radjquit` and project key `Radjquit_btg_docker_nginx`, set in `sonar-project.properties`.

1. In SonarQube Cloud, open the project → Administration → **Analysis Method**, and turn off **Automatic Analysis**. Otherwise the CI analysis is refused.
2. Create a token (My Account → Security) and store it as the `SONAR_TOKEN` secret in btg_infra.

The analysis runs on every PR and every push to `main`, except when only `versions.env` changes (SHA bumps).

## 6. How a release works

1. Merging to `main` in btg_back builds the image `ghcr.io/radjquit/btg/btg_back:<full SHA>`, then opens (or replaces) a PR in btg_infra on `bump/btg_back` that sets `BACK_SHA`.
2. Merging a change to `dockerfile` in btg_infra builds `btg_nginx:<full SHA>`, then opens (or replaces) a PR on `bump/nginx` that sets `INFRA_SHA`.
3. Merge the bump PRs you want to release. Merging alone does not deploy.
4. In btg_infra, go to Actions → **Deploy** → **Run workflow** on `main`. The workflow copies `compose.yaml`, `versions.env`, `deploy.sh` and `nginx/default.conf` to `/opt/btg` and runs `deploy.sh`. The script pulls the images, runs `docker compose up -d`, then checks the Nginx config with `nginx -t` and reloads Nginx. Any error fails the run. There is no automatic rollback.

To see what a deployment would do, without changing anything, run `./deploy.sh --dry-run` in `/opt/btg` on the VPS.

## 7. First deployment checklist

- [ ] Sections 1 to 5 are done.
- [ ] `versions.env` on `main` no longer holds placeholder SHAs (`0000…`). Merge the first `bump/btg_back` and `bump/nginx` PRs first. `FRONT_SHA` stays `latest` until btg_front publishes SHA tags.
- [ ] The certificates are in `/etc/nginx/certificates`.
- [ ] Run **Deploy**, then check `docker compose --env-file versions.env ps` in `/opt/btg`.
