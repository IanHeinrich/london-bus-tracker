# Deployment

How production runs. Nothing here is needed to work on the code: see
[local-setup.md](local-setup.md) for that.

One app on one small host (1 vCPU x86_64, 1.8 GB RAM, Ubuntu 24.04), shared
with other services. Production only, no staging. The stack is Caddy, a
one-shot `migrate`, the Serverpod `server` (monolith role) and a small
Postgres, defined in `deploy/compose.yaml`.

| File | What it is |
|---|---|
| `deploy/compose.yaml` | The production stack. Parameterised by `APP_NAME`, `SERVER_IMAGE` and `IMAGE_TAG` |
| `deploy/Caddyfile.tmpl` | Caddy config with domain placeholders, rendered per release |
| `deploy/deploy.sh` | Runs on the host: pull, migrate, migration gate, start, health check |
| `deploy/capture/` | The systemd unit for the feed capture |
| `deploy/tiles/` | Renders the map tiles |
| `deploy/local/` | Caddy only, in front of the local dev server: see [streaming-check.md](streaming-check.md) |

`.github/workflows/release.yml` does the release.

## Release flow

1. Run `tool/check.sh` (or `tool\check.ps1`), or wait for the **Checks**
   workflow to pass on `main`: it runs the same script on every pull request
   and push.
2. Tag the commit `vX.Y.Z` and push the tag.
3. `.github/workflows/release.yml` runs the same checks on the tag, and stops
   there if they fail. Otherwise its release job (about 5 to 8 minutes):
   1. checks the tag is `vX.Y.Z` and that the secrets below are set;
   2. builds `bustracker_server/Dockerfile` for `linux/amd64` with the repo
      root as context and pushes it to GHCR as
      `ghcr.io/<owner>/bustracker-server:vX.Y.Z`, using `GITHUB_TOKEN`. The
      owner is lowercased;
   3. builds the web app with the Flutter version in `.fvmrc`
      (`flutter build web --release --no-web-resources-cdn --csp` with the
      API address baked in) and packs it as `web-vX.Y.Z.tgz`;
   4. renders the Caddyfile, substituting `API_DOMAIN` and `APP_DOMAIN` (set
      at the top of the workflow) in `deploy/Caddyfile.tmpl`;
   5. takes the newest directory name in `bustracker_server/migrations/` as the
      expected migration;
   6. `scp`s `compose.yaml`, `deploy.sh`, the rendered `Caddyfile` and the web
      app tarball to `/opt/bustracker/` as the `deploy` user;
   7. runs `deploy.sh` over SSH.

The workflow runs on a pushed `v*` tag, or by hand from the Actions tab
(**Release**, *Run workflow*) with an existing tag, to redeploy it. It deploys
the tag's commit, whichever branch the run is started from. Runs queue behind
each other and are never cancelled part-way, so two releases never deploy at
once.

SSH uses a key written to a mode 600 file and the pinned host key below, with
`StrictHostKeyChecking=yes`. Nothing secret is printed.

### One-time GitHub setup

| Secret | Value |
|---|---|
| `DEPLOY_HOST` | The host's address. A secret so the public workflow logs mask it |
| `DEPLOY_SSH_KEY` | The private half of a key used only for deploys, its public half in the `deploy` user's `authorized_keys` |
| `DEPLOY_KNOWN_HOSTS` | The host key line, `<host> ssh-ed25519 AAAA...`, in `known_hosts` format |

`DEPLOY_HOST` and the host in `DEPLOY_KNOWN_HOSTS` must be written the same
way, or the pinned key does not match. Check the host key against the
fingerprint on the host itself (`ssh-keygen -lf
/etc/ssh/ssh_host_ed25519_key.pub`), not only over the network.

`gh secret set <NAME>` with no `--body` reads the value from stdin, which
keeps it out of shell history and the process list. `GITHUB_TOKEN` needs no
setup.

`deploy.sh` takes five arguments, so the same command works by hand:

```bash
/opt/bustracker/deploy.sh bustracker vX.Y.Z <migration> bustracker ghcr.io/<owner>/bustracker-server
```

| Argument | Value |
|---|---|
| app name | `bustracker`. Names the Compose project and the `/opt` and `/srv/data` directories |
| image tag | `vX.Y.Z` |
| migration | The newest directory name in `bustracker_server/migrations/`, e.g. `20261206130008782` |
| module | The key in `serverpod_migrations`: `bustracker` (the `moduleName` in each migration's `definition.json`) |
| server image | The GHCR path without the tag |

The script is safe to run again with the same arguments.

### What `deploy.sh` does, in order

1. Records which tag the `server` container is running now (the rollback
   target). Empty on a first deploy, or when the run repeats the running tag.
2. Pulls the images.
3. Starts Postgres and waits for its healthcheck.
4. Runs `migrate` explicitly, beside the old server, which keeps serving. A
   failed migration exits 1, which stops the script here.
5. **The gate:** reads `serverpod_migrations` for the module and aborts, with
   the server not started, unless the version equals the expected migration.
   At this point nothing has been replaced, so a gate failure leaves the old
   release serving.
6. Starts `server` on the new tag. This is the point of no return: Compose
   replaces the old container, and Caddy, if it is already running, proxies to
   the new one. The script then polls `POST /status/health` from inside the
   container (30 tries, 2 s apart) until it answers with a run mode.
7. Only if that is healthy: unpacks the web app build the release job sent
   (`web-<tag>.tgz`) into `/opt/bustracker/web/<tag>`, switches the `current` link
   to it and keeps the five newest builds (see "Web app"). Then makes
   `/opt/bustracker/tiles` if it is missing (see "Map tiles"), starts Caddy
   and reloads its config.
8. Removes dangling layers and this app's older image tags, keeping the new
   tag, the previous one and the two newest overall. It does not run
   `docker image prune -a`, because the host is shared with other services.

### When the new server does not come up

Step 6 failing covers a container that crash-loops (so `up --wait` itself
fails) as well as one that runs but never answers. In either case the script:

1. prints the last 40 lines of the server log;
2. says plainly that the new container has already replaced the old one, that
   Caddy was not reloaded by this run, and that the migration stays applied;
3. if step 1 found a previous tag, **rolls back**: starts `server` on that tag
   (its image is still on the host, by step 8 of the earlier deploy) and runs
   the same health check;
4. exits non-zero either way, so the release job shows red.

With no previous tag (a first deploy) there is nothing to roll back to, and
the script says so. If the rollback is itself unhealthy it says that
production is down and prints that log too.

A rollback restores the old code, not the old schema. Migrations are not
reversed, so the previous release must tolerate the new schema: add columns
and tables, and split a destructive change across two releases. A schema change
that old code cannot read needs a forward fix. To go back by hand later, run
`deploy.sh` with the earlier tag and its migration name.

## Traffic cameras

The server keeps TfL's traffic-camera (JamCam) list, refreshed hourly at :07
with one background TfL call, and serves each camera's latest still and 10 s
clip from its own cache. Riders' devices never contact TfL.

- **Stills:** `GET https://api.<domain>/cams/<id>.jpg`. The server holds each
  still for 60 s and sends `Cache-Control: public, max-age=60, s-maxage=60`,
  so Cloudflare serves repeats. TfL's grey "camera turned away" frame is
  answered 404 with `X-Camera-State: placeholder`.
- **Clips:** `GET https://media.<domain>/cams/<id>.mp4`, on their own
  DNS-only hostname (grey cloud in Cloudflare): Cloudflare's self-serve terms
  keep video off its CDN, so the API host refuses `.mp4` and the media host
  serves nothing else. Byte ranges are supported (iOS needs them). The app
  offers clips only when the server's `BUSTRACKER_CLIPS_BASE_URL` is set
  (passed through `compose.yaml`); unset means clips are off.
- **Turning clips on** needs, once: the `media` DNS record (A, the VPS
  address, DNS only), the Caddyfile with the `media.APP_DOMAIN` block and
  `media-src` in the web app's CSP, and `BUSTRACKER_CLIPS_BASE_URL` set to
  `https://media.<domain>`.
- **Check after a deploy:**
  `curl -sI https://api.<domain>/cams/<id>.jpg` twice: the second shows
  `cf-cache-status: HIT` (or `REVALIDATED`). A camera id comes from the app or
  from `select "cameraId" from traffic_camera where available limit 1`.
  With clips on, `curl -sI -H "Range: bytes=0-1" https://media.<domain>/cams/<id>.mp4`
  answers `206`, with no `cf-ray` header.

## Map tiles

The map's base layer is pre-rendered image tiles, not drawn on the phone:
512 px WebP (the @2x of 256), Daylight as `light` and Night as `dark`. Caddy
serves them straight from disk at
`https://api.londonbustracker.co.uk/tiles/v1/<style>/{z}/{x}/{y}.webp`; the
Dart server never sees these requests.

- **Where they live:** `/opt/bustracker/tiles/` on the host, one directory per
  version (`v1/light/...`, `v1/dark/...`). Compose mounts it read-only into
  Caddy at `/srv/tiles`. `deploy.sh` creates it, owned by `deploy`, if it is
  missing; a release never touches what is in it.
- **What Caddy answers:** a tile as `image/webp` with `Cache-Control: public,
  max-age=31536000, immutable` and `Access-Control-Allow-Origin: *` (the
  web app loads tiles from its own host); a missing tile as a bare 404, which the app
  draws as the style's land colour; a directory as 404, never a listing.
- **Uploading:** not part of a release. Copy the versioned folder up with
  rsync, as `deploy`:

  ```bash
  rsync -a --info=progress2 <render-output>/v1 deploy@<host>:/opt/bustracker/tiles/
  ```

  No `--delete` and no restart: Caddy reads the files as they land.
- **A new rendering is a new version.** Every cache treats a tile path as
  never changing, and phones keep tiles for up to a year, so never re-render
  into an existing `vN`. Upload the new set as `v<N+1>` beside the old one,
  then change the version in the app's tile address
  (`bustracker_flutter/lib/services/map_style_service.dart`) and ship an app
  release. Remove the old directory only once no installed app still asks for
  it.

## Web app

The Flutter web build is served at `https://londonbustracker.co.uk`;
`www.` redirects there. The release job builds it on every tag, with
`--no-web-resources-cdn` and the API address baked in, and `deploy.sh`
publishes it only once the new server is healthy, so pages and API move
together.

- **Where it lives:** `/opt/bustracker/web/<tag>/` per release, with
  `current` a relative link to the live one. Compose mounts `/opt/bustracker/web`
  read-only into Caddy at `/srv/web`; Caddy serves `/srv/web/current`.
- **Caching:** every file is `Cache-Control: no-cache` with an ETag, because
  Flutter names its files the same in every build. A new release shows on the
  next page load; there is no service worker (`web/flutter_bootstrap.js` loads
  the app without one).
- **Addresses:** any path that is not a file gets `index.html`, so
  `/search`, `/attribution` and the rest open directly, and `/privacy` is
  the plain page `privacy.html`.
- **Headers:** a content security policy allowing the app's own files,
  WebAssembly, the API over https and wss, `fonts.gstatic.com` (Flutter's
  fallback fonts) and traffic-camera clips from the media host; plus
  `nosniff`, a referrer policy, and location allowed for this site only.
- **The live feed:** the server lets a browser open the stream only from the
  sites in `allowedOrigins` (`bustracker_server/config/production.yaml`): the
  web app's address and `http://localhost:8200` (a local web build). The
  Android app sends no Origin and is always let in. The API's Caddy block also
  drops the Origin for those two, which releases before Serverpod 4.2 need.
- **Rolling back the pages:** switch the link by hand, as `deploy`. The five
  newest builds are kept for this:
  `ln -sfn <tag> /opt/bustracker/web/current.new && mv -T /opt/bustracker/web/current.new /opt/bustracker/web/current`.
  Redeploying an older tag from Actions is not a page rollback: it fails at
  the migration gate if a migration came after that tag, and a tag older than
  the web hosting ships a Caddyfile without the web app at all.
- **Check after a deploy:** open `https://londonbustracker.co.uk` (there is
  no sign-in),
  and see buses move.

## Other services behind Caddy

Caddy holds ports 80 and 443, so another service on the host needs a site block
in `deploy/Caddyfile.tmpl`. `forge-reports` is one. It has its own Compose
project and is not part of a release here.

- Caddy reaches it over the `edge` network, which `deploy.sh` makes when it is
  missing. Nothing else in this stack joins that network.
- When the service is stopped, its site answers 502 and the rest carries on.
- To remove it, take out its site block and release.

## Host setup

1. Install Docker Engine and the Compose plugin from
   [Docker's own apt repository](https://docs.docker.com/engine/install/ubuntu/).
   On a host that also forwards other traffic, check that traffic afterwards:
   Docker sets the `FORWARD` policy to `DROP`.
2. Add a 2 GB swapfile. The memory limits in `compose.yaml` assume it as a
   safety net.
3. Create a `deploy` user in the `docker` group, with the CI public key in its
   `authorized_keys`. That group is root-equivalent, so the CI key is the
   thing to protect.
4. Create the directories:

   ```bash
   sudo install -d -o deploy -g deploy /opt/bustracker
   sudo install -d /srv/data/bustracker/postgres
   ```

5. If the server image is private, log `deploy` in to GHCR with a token that
   has only `read:packages`. Without it, `docker compose pull` fails with a
   manifest-unknown error that reads like a bad tag.
6. Point the DNS records in `.github/workflows/release.yml` (`APP_DOMAIN`,
   `API_DOMAIN`) at the host and open only 22, 80 and 443. `publicHost` in
   `bustracker_server/config/production.yaml` is the same API name, baked
   into the image, so changing it needs a release.

### Host secrets

`/opt/bustracker/.env` holds every secret. Created by hand, mode 600, owned by
`deploy`, never committed and never in GitHub. Serverpod reads
`SERVERPOD_PASSWORD_<name>` from the environment, so `passwords.yaml` stays
local and out of the image.

| Name | Needed | What for |
|---|---|---|
| `SERVERPOD_PASSWORD_database` | required | Postgres password. Used by `postgres`, `migrate` and `server` |
| `SERVERPOD_PASSWORD_serviceSecret` | required | Serverpod's service secret (Insights and inter-server calls) |
| `SERVERPOD_PASSWORD_bodsApiKey` | required | BODS SIRI-VM feed key |
| `SERVERPOD_PASSWORD_tflAppKey` | optional | TfL Unified API app key. Anonymous calls work at a lower limit |
| `SERVERPOD_PASSWORD_brevoApiKey` | optional | Brevo key for health alert emails. Without it, or without the sender below, alerts are only logged |
| `SERVERPOD_PASSWORD_brevoSenderEmail` | optional | The From address: must be a verified Brevo sender |
| `SERVERPOD_PASSWORD_alertEmail` | optional | Where health alerts go (an email address). Empty means alerts are only logged |
| `SERVERPOD_PASSWORD_memoryLimitMb` | optional | The server container's memory limit for the memory alert; defaults to 448, the `mem_limit` in `compose.yaml` |

Generate the random ones on the host so they never pass through a chat or a
shell history on another machine. Run this **as the `deploy` user**
(`sudo -iu deploy`), not as root and not with a bare `sudo`: the file is
created by whoever runs the redirect, `deploy.sh` runs as `deploy` and must be
able to read it, and a root-owned mode 600 file is unreadable to it. The
`[ -e ... ]` guard stops a second run overwriting the secrets, which would
orphan the database password.

```bash
umask 077
if [ -e /opt/bustracker/.env ]; then
  echo '.env already exists, not overwriting' >&2
else
  {
    printf 'SERVERPOD_PASSWORD_database=%s\n' "$(openssl rand -base64 32)"
    printf 'SERVERPOD_PASSWORD_serviceSecret=%s\n' "$(openssl rand -base64 32)"
  } > /opt/bustracker/.env
fi
```

Then check ownership and permissions, and fix them if the file was made another
way (`sudo chown deploy:deploy /opt/bustracker/.env && chmod 600 /opt/bustracker/.env`):

```bash
ls -l /opt/bustracker/.env    # expect: -rw------- 1 deploy deploy
```

Then add the third-party keys with an editor (`nano /opt/bustracker/.env`). Do
not echo them on a command line.

Compose reads this file, so a value with `$` or a leading `#` needs quoting.
`base64` output never has either.

## Feed capture

The lab's `capture` command can run on the host as its own systemd unit,
outside Docker, recording the raw feeds that prediction work is scored
against. `deploy/capture/bustracker-capture.service` is the unit. What it
records, its keys and how to build and install it are in
[bustracker_lab/README.md](../bustracker_lab/README.md#running-it-on-a-server).

The capture and the server share one TfL app key (500 calls a minute): the
server allows itself 250, and the capture uses about 30.

## Reaching Insights

The Insights server (8081) is admin surface. It is not in the firewall, not in
the Caddyfile, and `config/production.yaml` gives it `publicHost: localhost`.
The web server (8082) is not routed either. Reach Insights over a tunnel to the
container's address on the Compose network:

```bash
IP=$(ssh deploy@<host> "docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' bustracker-server-1")
ssh -L 8081:$IP:8081 deploy@<host>
```

Then open `http://localhost:8081`. The address changes when the container is
recreated, so look it up each time.

## Memory budget

The limits in `compose.yaml` are ceilings, not expectations. The
whole stack uses 300-400 MB at rest.

| Service | Limit | Why |
|---|---|---|
| `caddy` | 96 MB | Go proxy for a handful of users |
| `postgres` | 320 MB | 64 MB `shared_buffers`, 20 connections, reclaimable page cache |
| `server` | 448 MB | The only footprint that follows the data: vehicle state and one socket per open app |
| `migrate` | 256 MB | Runs for seconds during a deploy, beside the old server |
| Total | 1120 MB | Worst case. Leaves about 680 MB for the OS, dockerd and other services, plus the swapfile |
