# SonarQube Cloud

This page explains how to connect the repositories to SonarQube Cloud, which analyses the code in their pipelines.

Each repository is analysed by the `sonar` job of its `pipeline.yml`. btg_infra uses organization `radjquit` and project key `Radjquit_btg_docker_nginx`, set in `sonar-project.properties`.

1. In SonarQube Cloud, open the project → Administration → **Analysis Method**, and turn off **Automatic Analysis**. Otherwise the CI analysis is refused.
2. In the `radjquit` organization, go to Administration → Organization settings → **Analysis**, and turn on **Enable secretless analysis for GitHub Actions**. It applies to every project linked to a GitHub repository.

There is no token to store: each run signs in through GitHub and gets a token that is valid for 30 minutes, for its own project only.

In btg_infra, the analysis runs on every PR and every push to `main`, except when only `versions.env` changes (SHA bumps).
