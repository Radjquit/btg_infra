# GitHub settings

This page explains how to configure GitHub for the pipelines, the releases and the deployments: the GitHub App, the protection of the version tags, the token for the board, the secrets and the variables.

## GitHub App for the bump PRs

The bump PRs into btg_infra are opened by a GitHub App, not by a personal token. The Release workflow uses the same app to create the version tags.

1. Go to GitHub → Settings → Developer settings → GitHub Apps → **New GitHub App**.
2. Give it a name (for example `btg-bump`) and any homepage URL. Under **Webhook**, untick **Active**.
3. Under **Repository permissions**, set **Contents** to Read and write and **Pull requests** to Read and write. Metadata: read-only is added automatically.
4. Under **Where can this GitHub App be installed?**, choose **Only on this account**, then create the app.
5. On the app page, note the **Client ID**, then **Generate a private key**. A `.pem` file is downloaded.
6. Click **Install App**, choose **Only select repositories**, and select **btg_infra** only.

Store the Client ID as `BUMP_APP_CLIENT_ID` and the content of the `.pem` file as `BUMP_APP_PRIVATE_KEY`, in the three repositories (see [Repository secrets and variables](#repository-secrets-and-variables)). Delete the local `.pem` afterwards.

## Protect the version tags

A tag that starts with `v` must only come from the Release workflow. A tag ruleset blocks these tags for everyone, administrators included, and lets the app through:

1. In btg_infra, go to Settings → Rules → **Rulesets** → **New ruleset** → **New tag ruleset**.
2. Name it `Version tags`, and set **Enforcement status** to **Active**.
3. Under **Bypass list**, add only the GitHub App (for example `btg-bump`), with **Always allow**.
4. Under **Target tags**, choose **Add target** → **Include by pattern**, and enter `v*`.
5. Select **Restrict creations**, **Restrict updates** and **Restrict deletions**, then create the ruleset.

Tags that don't start with `v` can still be created by hand.

## Token for the board

The Release workflow links the tickets to their version and cleans the board. The default token of a workflow can't access a board, so it needs a personal access token.

1. Go to GitHub → Settings → Developer settings → Personal access tokens → **Tokens (classic)** → **Generate new token (classic)**.
2. Give it a name (for example `btg-board`) and an expiration date.
3. Select only the scopes **public_repo** (under **repo**) and **project**.
4. Generate the token, and store it as `BOARD_TOKEN` in btg_infra (see [Repository secrets and variables](#repository-secrets-and-variables)).

This token can write to all your public repositories: store it nowhere else. When it expires, the Release workflow stops before releasing anything. Generate a new one and update `BOARD_TOKEN`.

## The production environment

The VPS secrets are stored in a GitHub environment, so that only a job that uses it, in a run on `main`, can read them:

1. In btg_infra, go to Settings → **Environments** → **New environment**, and name it `production`.
2. Under **Deployment branches and tags**, choose **Selected branches and tags**, then add a rule for the **branch** `main`. Add no tag: the Deploy workflow always runs from `main`, even when it deploys a tag.
3. Under **Environment secrets**, add the secrets below. Don't store them as repository secrets too: every branch can read those.

| Secret | Content | Used by |
|---|---|---|
| `VPS_HOST` | VPS host name or IP | `deploy.yml` |
| `VPS_USER` | `deploy` | `deploy.yml` |
| `VPS_PORT` | SSH port of the VPS (required: the Deploy workflow fails if it is not set) | `deploy.yml` |
| `VPS_SSH_KEY` | Private key `btg_deploy` ([Key pair](../vps/installation.md#key-pair)) | `deploy.yml` |
| `VPS_KNOWN_HOSTS` | `ssh-keyscan` output line ([Host key](../vps/installation.md#host-key)) | `deploy.yml` |

## Repository secrets and variables

Add these under Settings → Secrets and variables → Actions → **Secrets**.

| Repository | Secret | Content | Used by |
|---|---|---|---|
| btg_infra | `BUMP_APP_CLIENT_ID` | [GitHub App](#github-app-for-the-bump-prs) Client ID | `pipeline.yml`, `release.yml` |
| btg_infra | `BUMP_APP_PRIVATE_KEY` | [GitHub App](#github-app-for-the-bump-prs) private key | `pipeline.yml`, `release.yml` |
| btg_infra | `BOARD_TOKEN` | [Token for the board](#token-for-the-board) | `release.yml` |
| btg_back | `BUMP_APP_CLIENT_ID` | Same GitHub App Client ID | `pipeline.yml` |
| btg_back | `BUMP_APP_PRIVATE_KEY` | Same GitHub App private key | `pipeline.yml` |
| btg_front | `BUMP_APP_CLIENT_ID` | Same GitHub App Client ID | `pipeline.yml` |
| btg_front | `BUMP_APP_PRIVATE_KEY` | Same GitHub App private key | `pipeline.yml` |

Add this under Settings → Secrets and variables → Actions → **Variables**:

| Repository | Variable | Content | Used by |
|---|---|---|---|
| btg_back | `PACKAGE_ADDRESS` | `ghcr.io/radjquit/btg/btg_back` | `pipeline.yml` |
| btg_front | `PACKAGE_ADDRESS` | `ghcr.io/radjquit/btg/btg_front` | `pipeline.yml` |
| btg_infra | `PACKAGE_ADDRESS` | `ghcr.io/radjquit/btg/btg_nginx` | `pipeline.yml` |
