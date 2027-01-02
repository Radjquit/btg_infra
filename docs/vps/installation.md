# Install the VPS

This page explains how to prepare the VPS before the first deployment. Do each step once, by hand. [File architecture](file-architecture.md) shows what these steps create.

For a first installation, do the steps of this page, then configure [GitHub](../cicd/github.md) and [SonarQube Cloud](../cicd/sonarqube.md), and finish with the [checklist](#first-deployment-checklist).

Requirements: Docker Engine with the Docker Compose v2 plugin (`docker compose version` must work), and SSH access with `sudo`.

## Deploy user

Create a dedicated user, and let it use Docker:

```bash
sudo adduser --disabled-password --gecos "" deploy
sudo usermod -aG docker deploy
```

> Membership of the `docker` group is equivalent to root access on the host. Use this user for deployments only.

## Deployment folder

The Deploy workflow copies its files to `/opt/btg` (with the Nginx config in `/opt/btg/nginx/`) and runs `deploy.sh` there:

```bash
sudo mkdir -p /opt/btg/nginx
sudo chown -R deploy:deploy /opt/btg
```

## TLS certificates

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

## Nginx logs

Nginx writes its access and error logs to `/var/log/btg/nginx`. logrotate starts a new file every day, compresses the older ones and deletes them after 10 days.

### Create the Nginx log folder

```bash
sudo mkdir -p /var/log/btg/nginx
sudo chown -R 101:101 /var/log/btg/nginx
sudo chmod 755 /var/log/btg/nginx
```

User 101 is the one that runs Nginx in its container. Without the `chown`, Nginx can't write its logs and doesn't start.

### Install the logrotate configuration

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

After the first deployment, [check the rotation](logs.md#check-the-nginx-rotation).

## Back and front logs

The back and the front write their logs to `/var/log/btg/back` and `/var/log/btg/front`. They rotate their files themselves, without logrotate. Create the folders before you deploy a version that writes these files:

```bash
sudo mkdir -p /var/log/btg/back /var/log/btg/front
sudo chown -R 10001:10001 /var/log/btg/back
sudo chown -R 1000:1000 /var/log/btg/front
sudo chmod 755 /var/log/btg/back /var/log/btg/front
```

Users 10001 and 1000 are the ones that run the back and the front in their containers. As for Nginx, only they can write the logs, and every user of the VPS can read them.

After the deployment, [check the log files](logs.md#check-the-back-and-front-files).

## SSH access for the Deploy workflow

### Key pair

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

### Host key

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

### Check the access

```bash
ssh -i btg_deploy -p <vps-port> deploy@<vps-host> docker compose version
```

### When the host key changes

The host key changes when the VPS is reinstalled or its SSH host keys are regenerated. The `[host]:port` entry also changes when you move to another server, IP, host name or SSH port. Deploys then fail with `Host key verification failed`. That is the protection working, not a bug: redo the steps above, and update `VPS_KNOWN_HOSTS` (and `VPS_HOST` or `VPS_PORT` if they changed).

[Secrets](../cicd/github.md#the-production-environment) explains where to store `VPS_SSH_KEY` and `VPS_KNOWN_HOSTS`.

## First deployment checklist

- [ ] All the sections above are done.
- [ ] The [GitHub settings](../cicd/github.md) and [SonarQube Cloud](../cicd/sonarqube.md) are configured.
- [ ] `versions.env` on `main` no longer holds placeholder SHAs (`0000…`). Merge the first bump PR of each image first.
- [ ] The certificates are in `/etc/nginx/certificates`, and user 101 can read the key.
- [ ] The Nginx log folder belongs to user 101, and the logrotate configuration is installed.
- [ ] The log folders of the back and the front exist and belong to users 10001 and 1000.
- [ ] Run **Release** with the deployment box ticked, then check `docker compose --env-file versions.env ps` in `/opt/btg`.
