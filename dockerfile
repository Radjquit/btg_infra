# Official Nginx image that runs without root, as user 101 (nginx).
# On the VPS, this user must be able to read the TLS key and write the logs: see INSTALL.md, sections 1.3 and 1.4.
FROM nginx/nginx-unprivileged:1.30.9-alpine
# nginx/default.conf is mounted in compose, config change only needs an Nginx reload.

EXPOSE 80 443
