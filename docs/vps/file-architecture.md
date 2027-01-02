# File architecture

This page shows the folders and files that BTG needs to run: where they are on the VPS, what they do, who owns them, and which repository they come from. [Install the VPS](installation.md) explains how to create them.

## On the VPS

```text
/
├── opt/btg/                                  deployment folder
│   ├── compose.yaml                          describes the three containers
│   ├── versions.env                          version of each image
│   ├── deploy.sh                             deploys, starts and stops the site
│   └── nginx/
│       └── default.conf                      Nginx configuration
├── etc/
│   ├── nginx/certificates/
│   │   ├── radjquit.com.crt                  TLS certificate
│   │   └── radjquit.com.key                  TLS private key
│   └── logrotate.d/
│       └── btg-nginx                         rotation of the Nginx logs
├── var/log/btg/
│   ├── nginx/
│   │   ├── access.log                        requests received (+ log rotation)
│   │   └── error.log                         errors and messages of Nginx (+ log rotation)
│   ├── back/
│   │   └── back.log                          back logs (+ log rotation)
│   └── front/
│       └── front.log                         front logs (+ log rotation)
└── home/deploy/.ssh/
    └── authorized_keys                       public key of the Deploy workflow
```

Docker keeps the images, the containers and its own copy of the logs in its own folder, `/var/lib/docker` by default. Don't open or change it by hand: use the [Docker commands](../cicd/deployment.md#other-docker-commands).

## Who writes each file

| File | Written by | When |
|---|---|---|
| Everything in `/opt/btg` | The Deploy workflow | At each deployment |
| The certificate and its key | You | At the installation, and when you renew the certificate |
| `btg-nginx` | You | At the installation |
| The logs of Nginx | Nginx. logrotate renames, compresses and deletes the older ones. | All the time |
| The logs of the back and the front | Each application, which also compresses and deletes its older files | All the time |
| `authorized_keys` | You | At the installation, and when you change the key |

Don't change the files of `/opt/btg` by hand: the next deployment replaces them. Change them in `btg_infra`, then release and deploy.

[Logs](logs.md) explains how to read the log files, and how long they are kept.

## Owners and permissions

| Path | Owner | Permissions |
|---|---|---|
| [`/opt/btg`](installation.md#deployment-folder) and what it contains | `deploy:deploy` | Default |
| [`/etc/nginx/certificates/radjquit.com.crt`](installation.md#tls-certificates) | Any | User 101 must be able to read it |
| [`/etc/nginx/certificates/radjquit.com.key`](installation.md#tls-certificates) | `root:101` | `640` |
| [`/etc/logrotate.d/btg-nginx`](installation.md#install-the-logrotate-configuration) | `root:root` | Default |
| [`/var/log/btg/nginx`](installation.md#create-the-nginx-log-folder) | `101:101` | `755` |
| [`/var/log/btg/back`](installation.md#back-and-front-logs) | `10001:10001` | `755` |
| [`/var/log/btg/front`](installation.md#back-and-front-logs) | `1000:1000` | `755` |
| [`/home/deploy/.ssh`](installation.md#key-pair) | `deploy:deploy` | `700` |
| [`/home/deploy/.ssh/authorized_keys`](installation.md#key-pair) | `deploy:deploy` | `600` |

The users 101, 10001 and 1000 are those of the containers. They don't need an account on the VPS.

To check them, run:

```bash
sudo stat -c '%U:%G (%u:%g) %a %n' \
  /opt/btg /opt/btg/nginx \
  /etc/nginx/certificates/radjquit.com.crt /etc/nginx/certificates/radjquit.com.key \
  /etc/logrotate.d/btg-nginx \
  /var/log/btg/nginx /var/log/btg/back /var/log/btg/front \
  /home/deploy/.ssh /home/deploy/.ssh/authorized_keys
```

Each line shows the owner by name, then by number, then the permissions and the path. An owner without an account on the VPS appears as `UNKNOWN`: look at the number.

## In the repositories

These files are written in the repositories, and reach the VPS in two ways:

```text
btg_infra/
├── compose.yaml            ─┐
├── versions.env             │  copied to /opt/btg
├── deploy.sh                │  by the Deploy workflow
├── nginx/default.conf      ─┘
└── dockerfile              ─┐
btg_back/                    │  built as images by the pipelines,
└── Dockerfile               │  then downloaded from ghcr.io
btg_front/                   │  by deploy.sh
└── Dockerfile              ─┘
```

The Dockerfiles are never on the VPS: only the images built from them are.

| File | Role |
|---|---|
| [`compose.yaml`](../../compose.yaml) | Image, variables, mounted folders and health check of each container. Only Nginx publishes ports. |
| [`versions.env`](../../versions.env) | `BACK_SHA`, `FRONT_SHA` and `INFRA_SHA`: the version of each image. Changed by the bump pull requests. |
| [`deploy.sh`](../../deploy.sh) | Runs the Docker commands of a deployment. See [Manual commands on the VPS](../cicd/deployment.md#manual-commands-on-the-vps). |
| [`nginx/default.conf`](../../nginx/default.conf) | Routes: `/api/` goes to the back, everything else to the front |
| [`dockerfile`](../../dockerfile) of `btg_infra` | Builds the image `btg_nginx`: the official Nginx, with the latest security updates |
| [`Dockerfile`](https://github.com/Radjquit/btg_back/blob/main/Dockerfile) of `btg_back` | Builds the image `btg_back`: Java and the application |
| [`Dockerfile`](https://github.com/Radjquit/btg_front/blob/main/Dockerfile) of `btg_front` | Builds the image `btg_front`: Node and the built site |

## In the containers

`compose.yaml` mounts some folders of the VPS in the containers. They see nothing else of the VPS.

| Container | Runs as user | Folder on the VPS | Folder in the container | Access |
|---|---|---|---|---|
| Nginx | 101 | `/opt/btg/nginx` | `/etc/nginx/conf.d` | Read only |
| Nginx | 101 | `/etc/nginx/certificates` | `/certificates` | Read only |
| Nginx | 101 | `/var/log/btg/nginx` | `/var/log/nginx` | Read and write |
| Back | 10001 | `/var/log/btg/back` | `/var/log/btg/back` | Read and write |
| Front | 1000 | `/var/log/btg/front` | `/var/log/btg/front` | Read and write |

The applications come from their image, not from the VPS: `/app/java-application.jar` in the back, and `/app/dist` in the front.

The back has no folder for its data: its database is in memory, and is lost when the container stops.
