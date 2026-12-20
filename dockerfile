FROM nginx:stable-alpine
# The site config is not baked into the image: nginx/default.conf is mounted
# read-only (as the nginx/ folder) by compose.yaml, so a config change only needs an Nginx reload.

EXPOSE 80 443
