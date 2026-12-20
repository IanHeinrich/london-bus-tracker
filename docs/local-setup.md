# Local setup

## Prerequisites

| | Version | Note |
|---|---|---|
| Flutter | 3.47.0 | Pinned in `.fvmrc` at the repo root. Use FVM or install that version |
| Dart | the one bundled with Flutter | |
| Docker | any recent | Docker Desktop on Windows and macOS. Runs the dev and test Postgres |
| Serverpod CLI | **4.0.0-beta.4, exactly** | Must match the package pins |
| Stacked CLI | latest | For creating views and services in `bustracker_flutter` |

```bash
dart pub global activate serverpod_cli 4.0.0-beta.4
dart pub global activate stacked_cli
```

The Serverpod pin is exact, not a caret range, so the CLI and the packages
cannot drift apart. When you bump one, bump the CLI and every package pin in
the same commit.

On Windows, `dart pub global activate` installs `serverpod` and `stacked` as
`.bat` shims only. PowerShell finds them; Git Bash does not, so call
`serverpod.bat` and `stacked.bat` there.

## First run

Run each step from the directory named.

1. **Resolve packages** (repo root). This is a pub workspace, so one command
   covers every package.

   ```bash
   flutter pub get
   ```

2. **Secrets** (`bustracker_server/config/`). Create `passwords.yaml` for
   local work, with `development` and `test` sections whose `database`
   passwords match `POSTGRES_PASSWORD` for `postgres` and `postgres_test` in
   `docker-compose.yaml`, plus a `serviceSecret` per section. The
   `development` section may also have:

   | Key | What it is |
   |---|---|
   | `bodsApiKey`, `tflAppKey` | The feed keys; without BODS there are no live buses |
   | `alertEmail`, `brevoApiKey`, `brevoSenderEmail` | Optional. Health alerts: emailed through Brevo when both Brevo keys are set (in any run mode), otherwise only logged |

   The `test` section needs none of these: the tests set their own. It is
   git-ignored; never commit it. `tool/check` runs the server tests without it by reading
   the test password from `docker-compose.yaml`. Production secrets come from
   `SERVERPOD_PASSWORD_*` environment variables on the (Linux) host. On Windows
   Dart upper-cases environment variable names, so locally only the fixed names
   such as `SERVERPOD_DATABASE_PASSWORD` work.

3. **Start Postgres** (`bustracker_server/`).

   ```bash
   docker compose up -d
   ```

   | Service | Host port | Use |
   |---|---|---|
   | `postgres` | 8190 | Development database |
   | `postgres_test` | 9190 | Server integration tests |

   The ports are 8190 and 9190, not Serverpod's default 8090 and 9090,
   because other projects on the same machine can hold those.

4. **Start the server** (`bustracker_server/`). Either:

   ```bash
   serverpod start
   ```

   which runs the server and applies migrations in development, or:

   ```bash
   dart bin/main.dart --apply-migrations
   ```

   to run the server alone.

5. **Run the app** (`bustracker_flutter/`). The server URL is a compile-time
   define.

   ```bash
   flutter run --dart-define=SERVER_URL=http://localhost:8180
   ```

   From an Android emulator, use `http://10.0.2.2:8180`. From a phone on the
   same network, use the computer's LAN address.

   The map's base tiles do not come from `SERVER_URL`: the dev server has
   none. They are public static files, so every build uses production's,
   `https://api.londonbustracker.co.uk/tiles/v1/...`, unless told otherwise.
   To try other tiles, point `TILES_URL` at whatever serves a `tiles/`
   folder of the same layout:

   ```bash
   flutter run --dart-define=SERVER_URL=http://localhost:8180 --dart-define=TILES_URL=http://localhost:8099/
   ```

6. **No accounts.** The app has no sign-in: it opens straight to the map,
   and favourites are stored on the device.

## Checks

One script runs every analyse and test step, and it is the gate before a
release. Run it from the repo root.

```bash
tool/check.sh
```

```powershell
tool\check.ps1
```

It checks formatting, analyses every package with `--fatal-infos`, starts
`postgres_test`, runs every package's tests and builds the web app.

## Generating code

| After changing | Run | From |
|---|---|---|
| Server models or endpoints | `serverpod generate` | `bustracker_server/` |
| Server models | `serverpod create-migration` | `bustracker_server/` |
| App views, services, routes, freezed models | `stacked generate` | `bustracker_flutter/` |

Commit the generated files and the migration. See
[engineering-rules.md](engineering-rules.md).
