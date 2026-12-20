# Streaming check

Serverpod's streaming methods use WebSockets, and Caddy must pass them
through. `deploy/local/` runs the production Caddy
minor, with the same proxy rules and no TLS, in front of the dev server.

## What streaming uses

In Serverpod 4.0.0-beta.4 every streaming method, whichever endpoint it is on,
is multiplexed over one WebSocket at **`GET /v1/websocket`** on the API server
(port 8080). The server registers the route in `serverpod/lib/src/server/server.dart`
and the client builds the URL in `serverpod_client`'s `serverpod_client_shared.dart`
by switching the scheme to `ws` or `wss` and setting that path. There are no
other upgrade paths. Liveness: the server pings every 30 s and the client every
20 s with a 40 s idle timeout.

`deploy/Caddyfile.tmpl` proxies everything to `server:8080` with no matcher or
header rule on that path, excludes it from `encode`, and sets
`stream_close_delay 10m` so open streams survive a Caddy reload. It sets no
`stream_timeout`, so nothing caps a stream's lifetime.

## Run it

From the repo root. 
1. Start the dev Postgres (port 8190) and the dev server, from
   `bustracker_server/`:

   ```bash
   docker compose up -d
   serverpod start    # serverpod.bat start in Git Bash
   ```

   Instead of `serverpod start`, `dart bin/main.dart --apply-migrations` runs
   the same server. Check it answers:
   `curl -s -o /dev/null -w "%{http_code}" http://localhost:8180/` prints `200`.

   Live buses need the BODS key in `config/passwords.yaml`. Without it the
   stream still works but every snapshot lists zero vehicles, which is enough
   to check the proxy and not enough to see deltas carry buses.
2. Start Caddy, from the repo root:

   ```bash
   docker compose -f deploy/local/compose.yaml up -d
   ```

   It listens on `http://localhost:8880/` (loopback only) and proxies to
   `host.docker.internal:8180`.
3. Plain HTTP through the proxy:

   ```bash
   curl -s -X POST -H 'Content-Type: application/json' -d '{}' http://localhost:8880/status/health
   ```

   Expect the same JSON as from port 8180.
4. The upgrade, with no client:

   ```bash
   curl -i --max-time 3 -N \
     -H 'Connection: Upgrade' -H 'Upgrade: websocket' \
     -H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' \
     http://localhost:8880/v1/websocket
   ```

   Expect `HTTP/1.1 101 Switching Protocols`. `curl` then waits until
   `--max-time` ends it, which is normal. Run it against `:8180` as well to
   compare.
5. A real stream through Caddy, with the smoke client (next section), from
   `bustracker_lab/`:

   ```bash
   dart run bustracker_lab stream-smoke --server http://localhost:8880/ --seconds 90
   ```

6. While that runs, about 30 seconds in, reload Caddy from a second terminal:

   ```bash
   docker compose -f deploy/local/compose.yaml exec caddy caddy reload --force --config /etc/caddy/Caddyfile
   ```

   In Git Bash, prefix it with `MSYS_NO_PATHCONV=1`, or Git Bash rewrites
   `/etc/caddy/...` into a Windows path and the reload silently fails.

   `--force` matters: without it Caddy sees an unchanged config and does
   nothing, so the stream would survive for the wrong reason. The smoke client
   must keep printing updates and finish `PASS`. To see that the check can
   fail, remove `stream_close_delay` from `deploy/local/Caddyfile`, run
   `docker compose -f deploy/local/compose.yaml up -d --force-recreate`, repeat
   steps 5 and 6, and expect the stream to be cut at the reload (a `FAIL` with
   a `WebSocketClosedException`). Put the line back afterwards.
7. Stop Caddy: `docker compose -f deploy/local/compose.yaml down`.

If step 3 fails with a connection error, check the dev server is listening on
8180 and that Docker Desktop is running. The server binds all interfaces, so
the host is reachable from the container.

## The streaming smoke client

`bustracker_lab stream-smoke` is a Dart client built on `bustracker_client`. It
subscribes to `client.live.subscribe`, prints every update, and exits 0 only if
a snapshot arrived and the stream stayed up for the whole run.

```bash
dart run bustracker_lab stream-smoke \
  --server http://localhost:8880/ \
  [--box minLat,minLon,maxLat,maxLon] \
  [--seconds 60]
```

| Option | Default | Meaning |
|---|---|---|
| `--server` | `http://localhost:8180/` | The server, or `http://localhost:8880/` to go through Caddy |
| `--box` | `51.45,-0.20,51.55,-0.05` | The viewport, central London. The server refuses a box over 0.2 by 0.3 degrees |
| `--seconds` | `60` | How long to keep the stream open |

It sends the first subscription at once, and halfway through narrows the box
to its middle half, which the server answers with a fresh snapshot. Each line
is the elapsed time, `snapshot` or `delta`, the vehicle and removal counts,
`truncated` and the server's clock. The last line is `PASS` or `FAIL` with the
snapshot count, how many came after the box change, and the delta count.

| Exit | Meaning |
|---|---|
| 0 | A snapshot arrived and the stream stayed up for the full duration |
| 1 | The stream errored, closed early or sent no snapshot. The error's type is on stderr, e.g. `WebSocketConnectException` (nothing listening, or the proxy refused the upgrade), `WebSocketClosedException` (the connection was cut) or `TooManyStreamsException` |
| 64 | Bad arguments |

Run it against `:8180` first, then `:8880`: if only the second fails, the
proxy is the cause.
