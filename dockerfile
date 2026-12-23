# Official Nginx image that runs without root, as user 101 (nginx).
# On the VPS, this user must be able to read the TLS key and write the logs: see INSTALL.md, sections 1.3 and 1.4.
# The pipeline always rebuilds the stage named "final", to get the latest security updates.
FROM nginx/nginx-unprivileged:1.31.10-alpine AS final

# Installs the security updates published since the image was built. This needs root.
USER root
RUN apk upgrade --no-cache
USER 101

# nginx/default.conf is mounted in compose, config change only needs an Nginx reload.

EXPOSE 80 443
