# btg_infra

The Nginx image, the deployed versions and the deployment of BTG to the VPS.

## Documentation

### VPS

| Page | Content |
|---|---|
| [Install the VPS](docs/vps/installation.md) | **Start here for a first installation.** Prepare the VPS: user, folders, certificates, logs and SSH access, with the checklist of the first deployment |
| [File architecture](docs/vps/file-architecture.md) | Folders and files needed to run BTG: where they are, what they do, their owner and where they come from |
| [Logs](docs/vps/logs.md) | Read and check the logs, and change their level |

### CI/CD

| Page | Content |
|---|---|
| [Pipelines](docs/cicd/pipelines.md) | What runs in each repository, how to release and deploy, and how a commit reaches the VPS |
| [Deployment](docs/cicd/deployment.md) | How a deployment works, how to go back to a previous version, and the commands to run on the VPS |
| [GitHub settings](docs/cicd/github.md) | GitHub App, version tags, board token, secrets and variables |
| [SonarQube Cloud](docs/cicd/sonarqube.md) | Connect the repositories to the code analysis |

### Application

| Page | Content |
|---|---|
| [Nginx setup](docs/application/nginx-setup.md) | Accepted host names, routes, and how Nginx gives the public address of the site to the back |
| [Swagger in production](docs/application/swagger.md) | Open Swagger on the production site |

### Other repositories

| Page | Content |
|---|---|
| [Shared jobs and Claude skills](https://github.com/Radjquit/btg_shared#readme) | What each CI job does, and how to set up Claude (in `btg_shared`) |
| [Front](https://github.com/Radjquit/btg_front#readme) and [back](https://github.com/Radjquit/btg_back#readme) | Their own documentation |

`CLAUDE.md` and `.claude/skills/infra` hold the rules that Claude follows in this repository.
