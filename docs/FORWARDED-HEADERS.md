# Forwarded headers

This page explains the `X-Forwarded-*` headers that Nginx sends to the back, and what to check when you change them.

## Why they are needed

Nginx receives `https://radjquit.com/api/users`, removes `/api` and calls the back over HTTP, on `/users`. The back can't see the public address, but Swagger needs it: its answers contain addresses that the browser then calls. Nginx sends the missing parts in headers, and the back uses them in the addresses it writes.

## The headers

They are in [`nginx/default.conf`](../nginx/default.conf), in `location /api/`:

| Header | Value | Use |
|---|---|---|
| `X-Forwarded-Prefix` | `/api` | Start of the path |
| `X-Forwarded-Proto` | `https` | Protocol |
| `X-Forwarded-Host` | `radjquit.com` | Host name |
| `X-Forwarded-Port` | Removed | The port is the default one of the protocol |
| `X-Forwarded-For` | IP addresses | Address of the visitor. The back doesn't use it. |

The back can't tell if a header comes from Nginx or from the visitor. Nginx must set or remove each one that changes the addresses. `X-Forwarded-For` is different: a visitor can add a false address to it, so don't use it for security.

## What to know

- The host name is always `radjquit.com`. If you open Swagger on `www.radjquit.com`, the browser should block "Try it out", because it calls another host.
- With `X-Forwarded-Proto`, the back knows that the visitor uses HTTPS, and sends `Strict-Transport-Security`. Browsers then use only HTTPS on `radjquit.com` and all its subdomains for one year, so every subdomain needs a valid certificate.
- The Docker health check calls the back directly, without these headers.

## Check a change

After the deployment, [open Swagger in production](INSTALL.md#open-swagger-in-production). The page must load the list of routes, and the server at the top must be `https://radjquit.com/api`.
