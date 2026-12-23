#!/usr/bin/env bash
# Runs ON THE HOST, shipped there by the release workflow.
#
# Lives in a script rather than inline YAML so the sequence is readable, and so
# the migration gate below can be reasoned about -- and rehearsed -- as one
# thing rather than as a line of a workflow file.
#
# Safe to run again with the same arguments: pulling, `up -d` and the migrate
# run are all no-ops when nothing has changed, and the gate and the health
# check only read.
#
# Usage: deploy.sh <app_name> <image_tag> <expected_migration> <serverpod_module> <server_image>
set -euo pipefail

APP="${1:?app name}"
TAG="${2:?image tag}"
EXPECTED="${3:?expected migration version}"
# The key the version is filed under in serverpod_migrations. Passed in rather
# than assumed equal to APP: the two differ for any app whose Serverpod module
# is not named like its host directory, and a deploy would then fail on a row
# that cannot exist.
MODULE="${4:?serverpod module name}"
# Full GHCR path without the tag, e.g. ghcr.io/owner/bustracker-server. Passed
# in rather than built from an owner here, so a repository transfer does not
# need an edit on the host.
SERVER_IMAGE="${5:?server image}"

DIR="/opt/$APP"

if [ ! -f "$DIR/.env" ]; then
  echo "$DIR/.env is missing." >&2
  echo "It holds the SERVERPOD_PASSWORD_* secrets and is created by hand once --" >&2
  echo "see 'Host secrets' in docs/deployment.md. Compose would otherwise fail" >&2
  echo "with an interpolation error that does not name the real problem." >&2
  exit 1
fi

COMPOSE=(docker compose -p "$APP" --env-file "$DIR/.env" -f "$DIR/compose.yaml")

# Compose interpolates these into compose.yaml. The secrets come from the env
# file instead and are never passed on a command line.
export APP_NAME="$APP"
export IMAGE_TAG="$TAG"
export SERVER_IMAGE

cd "$DIR"

# The tag the server is running now, if any, kept so a failed start can go
# back to it. Read before the pull, which changes nothing the container uses.
# Empty on a first deploy, and when this run is a repeat of the running tag
# (there is then nothing older to return to).
PREVIOUS_TAG=""
RUNNING_ID="$("${COMPOSE[@]}" ps -q server 2>/dev/null || true)"
if [ -n "$RUNNING_ID" ]; then
  RUNNING_IMAGE="$(docker inspect -f '{{.Config.Image}}' "$RUNNING_ID" 2>/dev/null || true)"
  case "$RUNNING_IMAGE" in
    "$SERVER_IMAGE":*) PREVIOUS_TAG="${RUNNING_IMAGE##*:}" ;;
  esac
fi
if [ "$PREVIOUS_TAG" = "$TAG" ]; then
  PREVIOUS_TAG=""
fi
if [ -n "$PREVIOUS_TAG" ]; then
  echo "==> Currently running $PREVIOUS_TAG; a failed start will roll back to it"
else
  echo "==> No earlier tag is running; a failed start cannot roll back"
fi

# The network Caddy shares with other services (compose.yaml).
# Compose refuses to start Caddy when an external network is missing.
if ! docker network inspect edge >/dev/null 2>&1; then
  echo "==> Creating the shared network"
  docker network create edge >/dev/null
fi

echo "==> Pulling $SERVER_IMAGE:$TAG"
"${COMPOSE[@]}" pull --quiet

echo "==> Starting the database"
"${COMPOSE[@]}" up -d --wait postgres

echo "==> Applying migrations"
# Run explicitly. The maintenance role exits 1 when a migration fails, which
# stops this script here with the old server still running. The assertion below
# also catches a run that succeeded without reaching the version this release
# expects, such as an image built without its newest migration.
"${COMPOSE[@]}" run --rm migrate

echo "==> Verifying the schema is at $EXPECTED"
# psql over the container's unix socket as the postgres superuser, which the
# image trusts locally -- so no password reaches a process listing.
ACTUAL="$("${COMPOSE[@]}" exec -T postgres \
  psql -U postgres -d "$APP" -At \
  -c "select version from serverpod_migrations where module = '$MODULE'" \
  | tr -d '[:space:]')"

if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "FAILED: serverpod_migrations[$MODULE] says '${ACTUAL:-<none>}', expected '$EXPECTED'." >&2
  echo "The server has NOT been started, so nothing is serving the wrong schema." >&2
  echo "Inspect with: docker compose -p $APP logs migrate" >&2
  exit 1
fi
echo "    schema is at $ACTUAL"

# Starts the server container and waits for it to answer, with $IMAGE_TAG as
# exported. Returns non-zero rather than exiting, so the caller can roll back.
#
# The status endpoint is called the way the app calls it (POST, empty JSON
# body), from inside the server container: no host port is published and the
# image's busybox wget is all it needs. Retried, because `up -d` returns when
# the process starts, not when Serverpod has finished booting. A reply naming
# the run mode proves the API server is serving endpoints, not merely that the
# port is open. A container that crash-loops makes `up --wait` itself fail,
# which is why that is inside the `if` and not left to `set -e`.
start_server_and_check() {
  if ! "${COMPOSE[@]}" up -d --wait server; then
    return 1
  fi
  local attempt body
  for attempt in $(seq 1 30); do
    if body="$("${COMPOSE[@]}" exec -T server wget -q -O- \
      --header 'Content-Type: application/json' --post-data '{}' \
      http://127.0.0.1:8080/status/health 2>/dev/null)" \
      && printf '%s' "$body" | grep -q '"runMode"'; then
      echo "    $body"
      return 0
    fi
    sleep 2
  done
  return 1
}

echo "==> Starting the server ($TAG)"
if ! start_server_and_check; then
  echo "FAILED: the server on $TAG did not become healthy (no /status/health answer within 60 s, or it would not stay up)." >&2
  echo "--- last 40 lines of the server log ---" >&2
  "${COMPOSE[@]}" logs --tail 40 server >&2 || true
  echo "---" >&2
  echo "The new server container has already replaced the old one. If Caddy was" >&2
  echo "already running it still proxies to \`server\`, so the site is serving" >&2
  echo "whatever that container is doing. Caddy was not reloaded by this run." >&2
  echo "The migration above has been applied and is NOT undone." >&2

  if [ -z "$PREVIOUS_TAG" ]; then
    echo "There is no earlier tag to return to. Nothing is serving a healthy server." >&2
    exit 1
  fi

  echo "==> Rolling back to $PREVIOUS_TAG" >&2
  export IMAGE_TAG="$PREVIOUS_TAG"
  if start_server_and_check; then
    echo "Rolled back: $PREVIOUS_TAG is serving again. The database is still at" >&2
    echo "migration $EXPECTED; $PREVIOUS_TAG must tolerate that schema." >&2
  else
    echo "ROLLBACK FAILED: $PREVIOUS_TAG did not become healthy either. Production is down." >&2
    "${COMPOSE[@]}" logs --tail 40 server >&2 || true
  fi
  exit 1
fi

# The web app. The release job ships this tag's Flutter web build as
# web-<tag>.tgz, named by tag so a build left behind by a failed run can never
# be published under another tag. Unpacked beside the earlier builds and
# switched to only now, after the server on this tag is healthy, so the pages
# and the API move together; a failed start above exits before this and leaves
# the old pages live. The switch is one rename of a relative link, which Caddy
# (serving through the link) sees on the next request.
mkdir -p "$DIR/web"
WEB_TGZ="$DIR/web-$TAG.tgz"
if [ -f "$WEB_TGZ" ]; then
  echo "==> Publishing the web app ($TAG)"
  rm -rf "$DIR/web/$TAG.new" "$DIR/web/$TAG.old"
  mkdir -p "$DIR/web/$TAG.new"
  tar -xzf "$WEB_TGZ" -C "$DIR/web/$TAG.new"
  # Re-running a tag: point `current` at the fresh copy before the old one
  # goes, so the site never serves from a missing directory.
  if [ -d "$DIR/web/$TAG" ]; then
    ln -sfn "$TAG.new" "$DIR/web/current.new"
    mv -T "$DIR/web/current.new" "$DIR/web/current"
    mv "$DIR/web/$TAG" "$DIR/web/$TAG.old"
  fi
  mv "$DIR/web/$TAG.new" "$DIR/web/$TAG"
  ln -sfn "$TAG" "$DIR/web/current.new"
  mv -T "$DIR/web/current.new" "$DIR/web/current"
  rm -rf "$DIR/web/$TAG.old"
  # Keep the five newest builds, for switching back by hand
  # (docs/deployment.md, "Web app"). The one just published is the newest.
  ls -1dt "$DIR"/web/v*/ 2>/dev/null | tail -n +6 | xargs -r rm -rf
fi
# Uploads from earlier runs that never got this far.
rm -f "$DIR"/web-v*.tgz

echo "==> Starting Caddy"
# The map tiles are bind-mounted into Caddy. Made here, as the deploy user,
# so the rsync that uploads them can write to it: left to Docker, a missing
# directory is created owned by root.
mkdir -p "$DIR/tiles"
"${COMPOSE[@]}" up -d caddy

# A bind-mounted Caddyfile that changed on disk does not restart the container,
# so reload explicitly. Cheap, and a no-op when the config is unchanged.
#
# Retried, because `up -d` returns before a *recreated* container -- a new
# caddy image -- has its admin API listening.
for attempt in 1 2 3 4 5 6; do
  if "${COMPOSE[@]}" exec -T caddy caddy reload --config /etc/caddy/Caddyfile; then
    break
  fi
  if [ "$attempt" = 6 ]; then
    echo "FAILED: Caddy did not accept a reload; it is serving whatever config it started with." >&2
    exit 1
  fi
  sleep 2
done

echo "==> Removing images this deploy replaced"
# Not `docker image prune -af`: this host is shared with other
# services, and -a would delete every unused image on
# the box, not just ours. Dangling layers first, then this app's older tags,
# keeping the new one, the one it replaced (the rollback target) and the two
# newest images overall, so the last two releases are always on disk. `rmi`
# refuses an image a container is using, which is the safety wanted, and
# `|| true` covers a tag that is already gone.
docker image prune -f >/dev/null
KEEP=" $TAG ${PREVIOUS_TAG:-} "
for t in $(docker images --format '{{.Tag}}' "$SERVER_IMAGE" | head -n 2); do
  KEEP="$KEEP$t "
done
for t in $(docker images --format '{{.Tag}}' "$SERVER_IMAGE"); do
  case "$KEEP" in
    *" $t "*) ;;
    *) docker rmi "$SERVER_IMAGE:$t" >/dev/null 2>&1 || true ;;
  esac
done

echo "==> Deployed $APP $TAG"
