#!/usr/bin/env bash
# Deploy script, copied to the VPS deployment folder (/opt/btg) together with
# compose.yaml, versions.env and nginx/default.conf, and run there by deploy.yml.
#
# Usage: ./deploy.sh [--dry-run]
#   --dry-run  print the commands instead of running them.
set -euo pipefail

# Always work from the folder holding compose.yaml and versions.env.
cd "$(dirname "$0")"

DRY_RUN=false
COMPOSE=(docker compose --env-file versions.env)

usage() {
  echo "Usage: $0 [--dry-run]"
}

parse_args() {
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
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

pull_and_up() {
  run "${COMPOSE[@]}" pull
  # up -d only recreates the containers whose image or config changed.
  # --wait fails the deployment when the back or the front doesn't become healthy in time.
  run "${COMPOSE[@]}" up -d --wait --wait-timeout 60
}

reload_nginx() {
  # Validate the mounted config first, so a broken config is never loaded.
  run "${COMPOSE[@]}" exec -T nginx nginx -t
  # Graceful reload: new workers take the new config, old ones finish their requests.
  run "${COMPOSE[@]}" exec -T nginx nginx -s reload
}

main() {
  parse_args "$@"
  pull_and_up
  reload_nginx
  echo "Deployment finished."
}

main "$@"
