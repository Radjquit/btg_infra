# btg_infra

The Nginx image, the deployed versions and the deployment of BTG to the VPS.

## Documentation

| Page | Content |
|---|---|
| [Installation](docs/INSTALL.md) | Prepare the VPS, the secrets and the GitHub repositories, and how a deployment works |
| [Forwarded headers](docs/FORWARDED-HEADERS.md) | How Nginx gives the public address of the site to the back |
| [Pipelines](docs/PIPELINES.md) | What runs in each repository, how to release and deploy, and how a commit reaches the VPS |
| [Shared jobs and Claude skills](https://github.com/Radjquit/btg_shared#readme) | The CI jobs of the four repositories, and how to set up Claude (in `btg_shared`) |
| [Front](https://github.com/Radjquit/btg_front#readme) and [back](https://github.com/Radjquit/btg_back#readme) | Their own documentation |

`CLAUDE.md` and `.claude/skills/infra` hold the rules that Claude follows in this repository.
