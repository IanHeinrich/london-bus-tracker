#!/usr/bin/env bash
# Runs every analyse, format and test step before a release. Mirror of
# check.ps1: keep the two in step. Stops at the first failure.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

step() {
  printf '\n==> %s\n' "$*"
}

# Directories whose Dart files must be formatted. Generated code is filtered
# out below because `dart format` has no exclude option.
FORMAT_DIRS=(
  bustracker_core
  bustracker_lab
  bustracker_server/lib
  bustracker_server/test
  bustracker_server/bin
  bustracker_flutter/lib
  bustracker_flutter/test
)

check_format() {
  local dirs=() d
  for d in "${FORMAT_DIRS[@]}"; do
    if [ -d "$d" ]; then
      dirs+=("$d")
    else
      echo "note: $d does not exist, skipping"
    fi
  done

  local files=() f
  while IFS= read -r f; do
    files+=("$f")
  done < <(
    find "${dirs[@]}" -type f -name '*.dart' \
      ! -path '*/.dart_tool/*' \
      ! -path '*/build/*' \
      ! -path '*/lib/src/generated/*' \
      ! -name '*.g.dart' \
      ! -name '*.freezed.dart' \
      ! -name 'app.locator.dart' \
      ! -name 'app.router.dart' \
      ! -name 'serverpod_test_tools.dart' |
      sort
  )

  echo "${#files[@]} Dart files"
  if [ "${#files[@]}" -eq 0 ]; then
    return 0
  fi

  # Batches keep the command line under the Windows length limit.
  local batch=100 i
  for ((i = 0; i < ${#files[@]}; i += batch)); do
    dart format --output=none --set-exit-if-changed "${files[@]:i:batch}"
  done
}

step "dart pub get (workspace root)"
dart pub get

step "dart format (generated code excluded)"
check_format

for pkg in bustracker_core bustracker_lab bustracker_server; do
  step "dart analyze --fatal-infos: $pkg"
  (cd "$pkg" && dart analyze --fatal-infos)
done

step "flutter analyze --fatal-infos: bustracker_flutter"
(cd bustracker_flutter && flutter analyze --fatal-infos)

step "docker compose up postgres_test"
docker compose -f bustracker_server/docker-compose.yaml up -d --wait postgres_test

step "dart test: bustracker_core"
(cd bustracker_core && dart test)

if [ -d bustracker_lab/test ]; then
  step "dart test: bustracker_lab"
  (cd bustracker_lab && dart test)
fi

step "dart test: bustracker_server"
# A fresh clone has no git-ignored config/passwords.yaml, and test.yaml carries
# no database password. Take it from docker-compose.yaml (the one place it is
# written) via the environment, which overrides the file. Never printed.
if [ ! -f bustracker_server/config/passwords.yaml ]; then
  echo "note: no bustracker_server/config/passwords.yaml, using the postgres_test password from docker-compose.yaml"
  db_password="$(docker compose -f bustracker_server/docker-compose.yaml config --format json |
    dart tool/compose_password.dart postgres_test)"
  export SERVERPOD_DATABASE_PASSWORD="$db_password"
  unset db_password
fi
(cd bustracker_server && dart test)

step "flutter test: bustracker_flutter"
(cd bustracker_flutter && flutter test)

# The web target compiles separately from the tests, so a dart:io import or a
# plugin without a web implementation only shows up here.
step "flutter build web: bustracker_flutter"
(cd bustracker_flutter && flutter build web --release)

printf '\nAll checks passed.\n'
