FROM nginx:stable-alpine
# nginx/default.conf is mounted in compose, config change only needs an Nginx reload.

EXPOSE 80 443
