# Logs

This page explains how to read and check the logs on the VPS, and how to change their level. To create the log folders, see [Install the VPS](installation.md#nginx-logs). To see all their files, see [File architecture](file-architecture.md#on-the-vps).

| Application | Folder | Current file | New file | Who rotates | Kept |
|---|---|---|---|---|---|
| Nginx | `/var/log/btg/nginx` | `access.log` and `error.log` | Every day | logrotate | 10 days |
| Back | `/var/log/btg/back` | `back.log` | Every day at midnight UTC, or at 10 MB | The back | 10 days |
| Front | `/var/log/btg/front` | `front.log` | Every day at midnight UTC | The front | 10 files |

## Read the Nginx logs

```bash
tail -f /var/log/btg/nginx/access.log         # today, live
less /var/log/btg/nginx/access.log.1          # previous file, not compressed yet
zless /var/log/btg/nginx/access.log.2.gz      # older files, compressed
zgrep " 500 " /var/log/btg/nginx/access.log*  # search in all files, compressed or not
```

## Read the back and front logs

```bash
tail -f /var/log/btg/back/back.log                 # today, live
zless /var/log/btg/back/back.log.2026-12-29.0.gz   # an older day, compressed
zgrep "ERROR" /var/log/btg/back/back.log*          # search in all files, compressed or not
```

The front uses the same names, with `front` instead of `back`. Its folder also contains `front.log.txt`, the list of old files that it uses to delete them: don't remove it. The back also starts a new file when the current one reaches 10 MB: the number before `.gz` then goes up.

## Read the logs from Docker

The most recent logs of the three containers are also available from Docker, in `/opt/btg`. Docker keeps its own copy, limited to 3 files of 10 MB for each container, and lost when the container is recreated:

```bash
docker compose --env-file versions.env logs         # everything
docker compose --env-file versions.env logs nginx   # only Nginx
```

## Check the Nginx rotation

Once Nginx is running (after the first deployment), check the configuration without changing anything, then force one rotation:

```bash
sudo logrotate --debug /etc/logrotate.d/btg-nginx
sudo logrotate --force /etc/logrotate.d/btg-nginx
ls -l /var/log/btg/nginx
```

`access.log.1` and `error.log.1` must exist. Open the site, then check that the new request is in `access.log`.

logrotate runs by itself every day. On a system with systemd, `systemctl list-timers logrotate.timer` shows the next run.

## Check the back and front files

After the deployment, `back.log` and `front.log` must exist and contain the start of each application:

```bash
head /var/log/btg/back/back.log /var/log/btg/front/front.log
```

If a folder is missing or not writable, the application still starts, but only logs to the console. [Create the folders](installation.md#back-and-front-logs), then run `./deploy.sh restart` in `/opt/btg`.

## Change the log level for a while

The back and the front write the messages of level `info` and above. To see more, or less, choose `debug`, `info`, `warn` or `error` in `/opt/btg`, without a new release:

```bash
BACK_LOG_LEVEL=debug ./deploy.sh start    # the back
FRONT_LOG_LEVEL=debug ./deploy.sh start   # the front
```

To change both, write the two variables on the same line. To go back to `info`, run `./deploy.sh start` without them. The next deployment does it too.

- Each change recreates the container: the application is unavailable for a few seconds, and Docker's copy of its logs is lost. The log files are kept.
- Don't leave `debug` on. It writes much more, and can include details of the requests, which every user of the VPS can read.
- With an unknown level, the back doesn't start. The front uses `info`.
