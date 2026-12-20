# Build from the project root with:
# docker build -f bustracker_server/Dockerfile .

# Build stage
# Pinned exactly to the SDK the lockfile was resolved with locally: pubspec.lock
# needs Dart >=3.13, and the drift check below turns any difference into a
# hard failure. Bump together with the local SDK.
FROM dart:3.13.5 AS build

# Recreate the workspace with only the members this image needs, preserving the
# locked dependency versions.
#
# The root pubspec is COPIED rather than synthesised, because any
# `dependency_overrides` block lives there and pub honours that block only at a
# workspace root. A synthesised root without it would resolve differently from every
# local checkout. Copying it also keeps the pin in one place rather than
# restating it here, where it would drift silently.
#
# bustracker_client, bustracker_flutter and bustracker_lab are stripped from
# the `workspace:` list, because this image has the Dart SDK and not the
# Flutter one, and the root .dockerignore keeps all three out of the build
# context. The Flutter app would need the Flutter SDK to resolve; the client
# and the lab are simply not the server's.
#
# bustracker_core is the member that stays: the server depends on it
# (geometry, map matching, estimators), and a
# workspace member listed in the root pubspec must exist on disk or `dart pub
# get` fails outright rather than skipping it. Every member is therefore either
# copied in or sed'd out, and a new one is not optional here -- adding it to
# the root `workspace:` list without doing one of the two breaks the image
# build while every other check stays green.
#
# Carriage returns are stripped first so a CRLF checkout cannot make the
# deletes silently match nothing, and the grep fails the build if any of the
# three members survived the sed.
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
COPY bustracker_core bustracker_core
COPY bustracker_server bustracker_server
RUN sed -i \
  -e 's/\r$//' \
  -e '/^  - bustracker_client$/d' \
  -e '/^  - bustracker_flutter$/d' \
  -e '/^  - bustracker_lab$/d' \
  pubspec.yaml \
  && sed -i 's/\r$//' pubspec.lock \
  && ! grep -E 'bustracker_(client|flutter|lab)' pubspec.yaml

# Resolve against the committed lock, and fail on any drift from it.
#
# `dart pub get --enforce-lockfile` cannot be used here: stripping members
# drops the packages only they needed, and pub counts those removals as a
# lockfile change and refuses. So the check is done by hand instead: every
# name and version in the resolved lock must already be in the committed one.
# Packages may disappear; none may appear or move to another version.
RUN awk '/^  [a-z0-9_]+:$/ { name = $1 } /^    version:/ { print name, $2 }' \
    pubspec.lock | sort > /tmp/locked.txt \
  && dart pub get \
  && awk '/^  [a-z0-9_]+:$/ { name = $1 } /^    version:/ { print name, $2 }' \
    pubspec.lock | sort > /tmp/resolved.txt \
  && drift="$(comm -13 /tmp/locked.txt /tmp/resolved.txt)" \
  && if [ -n "$drift" ]; then \
    echo "Resolved versions differ from pubspec.lock:"; echo "$drift"; exit 1; \
  fi

# Compile the server executable.
WORKDIR /app/bustracker_server
RUN dart build cli --target bin/main.dart --output build
RUN mv build/bundle/bin/main build/bundle/bin/server

# Add a fallback for the copy of possibly missing directories.
RUN mkdir -p config web migrations

# Final stage
# Pinned like every other version in this repo: `latest` means two builds of
# the same commit can differ. Bump deliberately.
FROM alpine:3.23
WORKDIR /app

# Environment variables
ENV runmode=production
ENV serverid=default
ENV logging=normal
ENV role=monolith
# Off by default so the long-running server never touches the schema. Only the
# one-shot `migrate` service sets this, paired with role=maintenance, so
# exactly one process ever applies a migration.
ENV applymigrations=false

# Copy runtime dependencies
COPY --from=build /runtime/ /

# Copy compiled server executable and native libraries
COPY --from=build /app/bustracker_server/build/bundle/ ./

# Copy configuration files and resources
COPY --from=build /app/bustracker_server/config/ config/
COPY --from=build /app/bustracker_server/web/ web/
COPY --from=build /app/bustracker_server/migrations/ migrations/

# This file is required to enable the endpoint log filter in Insights.
COPY --from=build /app/bustracker_server/lib/src/generated/protocol.yaml lib/src/generated/protocol.yaml

# Not root. The process binds 8080-8082, all unprivileged, and writes
# nothing outside /tmp: config, web and migrations are read, and everything
# else it produces goes to stdout or the database. So an in-container root is
# a capability with no use except to whoever finds a way to run code here,
# and container escape and volume tampering both start easier from uid 0.
#
# The files above stay owned by root and world-readable, which is what we
# want: the server can read its own bundle and cannot rewrite it.
RUN adduser -D -u 10001 serverpod
USER serverpod

# Expose ports
EXPOSE 8080
EXPOSE 8081
EXPOSE 8082

# Define the entrypoint command
# Shell form, so the flag is appended only when applymigrations is literally
# "true". A ${applymigrations:+...} expansion would be wrong here: "false" is
# non-empty, so it would add the flag in exactly the case meant to suppress it.
# Serverpod does NOT fail a boot on a failed migration outside development mode,
# so the flag alone is not a safety net.
ENTRYPOINT ./bin/server --mode=$runmode --server-id=$serverid --logging=$logging --role=$role $([ "$applymigrations" = "true" ] && echo --apply-migrations)
