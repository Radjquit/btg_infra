# Nginx setup

This page explains how Nginx handles the requests that reach the VPS: which host names it accepts, where it sends each request, and the headers it adds. The configuration is in [`nginx/default.conf`](../../nginx/default.conf).

## Accepted host names

Nginx only answers for `radjquit.com` and `www.radjquit.com`.

| Request | Result |
|---|---|
| Accepted name, over HTTP | Redirect to HTTPS |
| Accepted name, over HTTPS | Sent to the front or the back: see [Routes](#routes) |
| IP address or any other name, over HTTP | Connection closed without an answer |
| IP address or any other name, over HTTPS | TLS handshake refused |
| HTTPS connection opened for an accepted name, but asking for another host | Connection closed without an answer |

The refused requests never reach the front or the back, so they add nothing to their logs.

### How it works

Nginx chooses a `server` block from the host name. When no `server_name` matches, it uses the block marked `default_server`. There is one for HTTP and one for HTTPS, and they only refuse requests:

- `return 444` closes the connection without an answer.
- `ssl_reject_handshake on` refuses the HTTPS connection before Nginx shows a certificate.

Keep `default_server` on these two blocks only. Without them, Nginx uses the first block of the same port for the unknown names.

### Check it

Run these commands on the VPS:

```bash
curl http://127.0.0.1/
curl -k https://127.0.0.1/
```

The first must answer `Empty reply from server`, and the second must fail with a TLS error. Then open `https://radjquit.com`: the site must work.

### Add a host name

1. Add the name to `server_name` in the HTTP block and in the HTTPS block of the site.
2. Check that the certificate on the VPS covers it: see [TLS certificates](../vps/installation.md#tls-certificates).
3. Check that the front accepts it: see [the integration page of `btg_front`](https://github.com/Radjquit/btg_front/blob/main/docs/installation/integration.md).

## Routes

| Path | Sent to |
|---|---|
| `/api/` | The back, on port 8080, without `/api`: `/api/users` becomes `/users` |
| Everything else | The front, on port 4000 |

## Forwarded headers

### Why they are needed

Nginx receives `https://radjquit.com/api/users`, removes `/api` and calls the back over HTTP, on `/users`. The back can't see the public address, but Swagger needs it: its answers contain addresses that the browser then calls. Nginx sends the missing parts in headers, and the back uses them in the addresses it writes.

### The headers

They are in `location /api/`:

| Header | Value | Use |
|---|---|---|
| `X-Forwarded-Prefix` | `/api` | Start of the path |
| `X-Forwarded-Proto` | `https` | Protocol |
| `X-Forwarded-Host` | `radjquit.com` | Host name |
| `X-Forwarded-Port` | Removed | The port is the default one of the protocol |
| `X-Forwarded-For` | IP addresses | Address of the visitor. The back doesn't use it. |

The back can't tell if a header comes from Nginx or from the visitor. Nginx must set or remove each one that changes the addresses. `X-Forwarded-For` is different: a visitor can add a false address to it, so don't use it for security.

### What to know about the headers

- The host name is always `radjquit.com`. If you open Swagger on `www.radjquit.com`, the browser should block "Try it out", because it calls another host. See [Swagger in production](swagger.md).
- With `X-Forwarded-Proto`, the back knows that the visitor uses HTTPS, and sends `Strict-Transport-Security`. Browsers then use only HTTPS on `radjquit.com` and all its subdomains for one year, so every subdomain needs a valid certificate.
- The Docker health check calls the back directly, without these headers.
