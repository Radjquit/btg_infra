# Pipelines

This page explains what runs in each repository, what starts it, and how a commit reaches the VPS. To prepare them, see [Install the VPS](../vps/installation.md), [GitHub settings](github.md) and [SonarQube Cloud](sonarqube.md).

## Repositories

| Repository | Role | Workflows |
|---|---|---|
| `btg_shared` | Holds the CI jobs | Reusable workflows in `.github/workflows`, and the steps they use in `ci` |
| `btg_back` | Application | `pipeline.yml` |
| `btg_front` | Application | `pipeline.yml` |
| `btg_infra` | Nginx image, deployed versions and deployment | `pipeline.yml`, `release.yml`, `deploy.yml` |

A `pipeline.yml` only says which jobs run, in which order and when. To change what a job does, change it in `btg_shared`: [Pipeline jobs](https://github.com/Radjquit/btg_shared/blob/main/docs/ci/pipeline-jobs.md) describes each job, and [CI overview](https://github.com/Radjquit/btg_shared/blob/main/docs/ci/overview.md) explains how to try a change.

The jobs are called at `@main`: a change merged in `btg_shared` applies to the next run of the three other repositories. Keep such a change compatible with the pipelines that already call the job. For example, a job that needs a new permission fails until every caller grants it.

## btg_back and btg_front

The two pipelines are the same, with Java jobs for the back and Node jobs for the front.

| Started by | What runs |
|---|---|
| Pull request | Tests, lint, Sonar and image scan, in parallel. If they all pass, the image is published with the tag `pr-<number>`, and its tags are posted as a comment. |
| Push to `main` | The same jobs. The image is published with the full commit SHA as a tag, and a bump pull request is opened in `btg_infra`. |
| `v*` tag | The same jobs without Sonar. The image is published with the version as a tag. No bump pull request. |

The Java and Node versions used by the tests are read from the `FROM` lines of the `Dockerfile`.

The lint job also checks the formatting, with `npm run format:check` in the front and `spotless:check` in the back. Prettier expects LF line endings, so the `.gitattributes` of `btg_front`, `btg_infra` and `btg_shared` makes Git check text files out with LF, even on Windows. In `btg_back`, `mvnw.cmd` keeps the CRLF line endings that Dependabot stores, and Git doesn't convert it.

## btg_infra

### Pipeline

| Started by | What runs |
|---|---|
| Pull request that changes the `dockerfile` | Sonar, then the Nginx image is built and scanned, but not published. |
| Pull request that only changes `versions.env` | Only "CI result". |
| Any other pull request | Sonar. |
| Push to `main` that changes the `dockerfile` | Sonar, then the Nginx image is built, scanned and published with the full commit SHA as its tag. A bump pull request is opened. |
| Push to `main` that only changes `versions.env` | Nothing. |
| Any other push to `main` | Sonar. |

The build only runs when the `dockerfile` changes, so that is also when the image gets new security updates.

### Release

Started by hand: Actions → **Release** → **Run workflow** on `main`, with the type of change (patch, minor or major). Tick **Deploy this version once it is released** to deploy it too: the box is unticked by default. It creates the next `vX.Y.Z` tag and a GitHub Release that lists the merged pull requests. The first version is `v1.0.0`.

A release gives a name to the state of the whole repository, including the SHAs in `versions.env`. The Nginx image keeps its SHA tag.

A tag that starts with `v` always comes from this workflow: a tag ruleset only lets the GitHub App it uses create, move or delete one (see [Protect the version tags](github.md#protect-the-version-tags)). Any other tag can be created by hand, but can't be deployed.

It also updates the [board](https://github.com/users/Radjquit/projects/4) and the tickets of the four repositories:

1. The tickets of "Done (main merge)" that are in the release are linked to a milestone named after the version, in their own repository.
2. The cards of "Previous Release" are archived. To see or restore them, open the menu of the board → **Archived items**.
3. The released tickets move to "Previous Release", and are listed in the GitHub Release.

A ticket is in the release when the code of its pull requests is: for `btg_back` and `btg_front`, the commit must be included in `BACK_SHA` or `FRONT_SHA`, so merge the bump pull request first. The same goes for `INFRA_SHA` when the `dockerfile` changed. Otherwise the ticket waits in "Done (main merge)" for the next release.

| Job | When it fails |
|---|---|
| Check the board | Nothing is released. The usual causes are an expired `BOARD_TOKEN` (see [Token for the board](github.md#token-for-the-board)) or a renamed column. The column names are in `ci/release-board/release-board.mjs` of `btg_shared`. |
| Create the release | The board is not changed. |
| Update the board | The release exists, but the board is not up to date, and the deployment is not started. Fix the cause, then use **Re-run failed jobs**: it also starts the deployment if the box was ticked. |
| Start the deployment | The release is complete. Use **Re-run failed jobs**, or run Deploy by hand. |

### Deploy

Started by the Release workflow when its box is ticked, or by hand: Actions → **Deploy** → **Run workflow**, with the version to deploy, for example `v1.1.0`. Leave **Use workflow from** on `main`: it chooses the workflow file, not what is deployed.

It deploys the files of that tag, with the SHAs written in its `versions.env`. Only an existing `vX.Y.Z` tag is accepted, so `main` can't be deployed. To go back to a previous version, deploy its tag. See [Deployment](deployment.md).

## How a SHA reaches the VPS

```mermaid
flowchart TD
  back[Merge to main in btg_back] --> backImage[btg_back image, tagged with the commit SHA]
  front[Merge to main in btg_front] --> frontImage[btg_front image, tagged with the commit SHA]
  nginx[Merge of a dockerfile change in btg_infra] --> nginxImage[btg_nginx image, tagged with the commit SHA]
  backImage --> bump[Bump pull request in btg_infra]
  frontImage --> bump
  nginxImage --> bump
  bump -- merged by hand --> versions[versions.env on main]
  versions -- Release, run by hand --> tag[vX.Y.Z tag]
  tag -- Deploy, by hand or from Release --> vps[VPS]
```

| Image | Variable in `versions.env` | Bump branch |
|---|---|---|
| `btg_back` | `BACK_SHA` | `bump/btg_back` |
| `btg_front` | `FRONT_SHA` | `bump/btg_front` |
| `btg_nginx` | `INFRA_SHA` | `bump/nginx` |

- The SHA is the one of the commit on `main` that built the image. To know what is in a deployed image, look up that commit in its repository.
- Each image has at most one open bump pull request. A new one replaces it.
- Merging a bump pull request deploys nothing.

## Image scan

The rule is the same for the three images: the scan fails on **critical and high** vulnerabilities that have a fix.

The last stage of each Dockerfile is named `final`. It installs the latest Alpine security updates, and the pipeline always rebuilds it instead of reusing its cache. A new Dockerfile needs a stage with that name too.

## The "CI result" check

It runs at the end of every pull request pipeline, and fails if a job failed, was cancelled, or was skipped when the change needed it. Require this check on `main`, rather than the jobs themselves: in `btg_infra`, some jobs don't run on every pull request.

## Dependabot

Every week, Dependabot looks for updates of the GitHub Actions and the base images, and opens pull requests. It also proposes new major versions, including those of Java, Maven, Node and Nginx. Read their release notes before merging: passing checks don't prove that the app supports them.

- In `btg_infra`, merging an update of the Nginx base image changes the `dockerfile`, so it publishes a new image and opens a bump pull request.
- In `btg_shared`, it updates the GitHub Actions used by the jobs.
