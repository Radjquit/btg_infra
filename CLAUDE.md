# btg_infra

The Nginx image, the deployed versions and the deployment of BeeTeaGether to the VPS. It also holds the documentation about several repositories.

The shared rules and the workflow are in `btg_shared/CLAUDE.md`, next to this repository. Read the `infra` skill (`.claude/skills/infra/SKILL.md`) before changing anything here, and the `pipeline` skill of `btg_shared` for the workflows.

## Structure

- `compose.yaml`: the three containers on the VPS (back, front and Nginx).
- `nginx/default.conf`: routes. `/api/` goes to the back, everything else to the front.
- `dockerfile`: the Nginx image.
- `versions.env`: the image of each application that gets deployed.
- `deploy.sh`: runs on the VPS, from the Deploy workflow or by hand.
- `docs`: installation and pipelines.

There is no format command here.
