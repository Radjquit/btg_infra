#!/usr/bin/env bash
# Deploy script, copied to the VPS deployment folder (/opt/btg) together with
# compose.yaml, versions.env and nginx/default.conf, and run there by deploy.yml.
# It can also be run by hand on the VPS, to deploy, stop, start, restart or remove the site.
# Run ./deploy.sh --help to see the commands.
set -euo pipefail

# Always work from the folder holding compose.yaml and versions.env.
cd "$(dirname "$0")"

ACTION=deploy
DRY_RUN=false
COMPOSE=(docker compose --env-file versions.env)

usage() {
  cat <<EOF
Usage: $0 [stop|start|restart|down] [--dry-run]

Without a command, it deploys: pulls the images, starts what changed and reloads Nginx.

Commands, for the back, the front and Nginx together:
  stop       stop everything, until the next start
  start      start the versions listed in versions.env
  restart    stop, then start
  down       stop everything and remove the containers and their network

Options:
  --dry-run  print the commands instead of running them
  -h, --help show this help
EOF
}

parse_args() {
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      stop | start | restart | down)
        if [[ "$ACTION" != deploy ]]; then
          echo "Only one command is allowed: $ACTION or $1" >&2
          exit 2
        fi
        ACTION="$1"
        ;;
      --dry-run) DRY_RUN=true ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        echo "Unknown argument: $1" >&2
        usage >&2
        exit 2
        ;;
    esac
    shift
  done
}

run() {
  echo "+ $*"
  if [[ "$DRY_RUN" == false ]]; then
    "$@"
  fi
}

pull_images() {
  run "${COMPOSE[@]}" pull
}

start_services() {
  # up -d only recreates the containers whose image or config changed.
  # --wait fails the deployment when the back or the front doesn't become healthy in time.
  run "${COMPOSE[@]}" up -d --wait --wait-timeout 60
}

stop_services() {
  run "${COMPOSE[@]}" stop
}

remove_services() {
  # Removes the containers and their network. Images and the log files on the VPS are kept.
  run "${COMPOSE[@]}" down
}

reload_nginx() {
  # Validate the mounted config first, so a broken config is never loaded.
  run "${COMPOSE[@]}" exec -T nginx nginx -t
  # Graceful reload: new workers take the new config, old ones finish their requests.
  run "${COMPOSE[@]}" exec -T nginx nginx -s reload
}

main() {
  parse_args "$@"
  case "$ACTION" in
    deploy)
      pull_images
      start_services
      reload_nginx
      ;;
    stop)
      stop_services
      ;;
    start)
      start_services
      reload_nginx
      ;;
    restart)
      stop_services
      start_services
      reload_nginx
      ;;
    down)
      remove_services
      ;;
  esac
  echo "Finished: $ACTION."
}

main "$@"
