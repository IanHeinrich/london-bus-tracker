# bustracker_lab

A Dart command line for recording and backtesting bus data, and for smoke
and load tests against a running server. It is never shipped: the server
Docker build strips this package.

```
dart run bustracker_lab
```

Unknown commands exit with status 64.

It depends on `bustracker_core` so backtests score the same code the server and
app run.

## Backtest

```
dart run bustracker_lab backtest --polls <polls.jsonl> --outbound <seq.json> --inbound <seq.json> [--line 73] [--matcher]
```

`--fixes <path>` takes the place of `--polls` to score a `capture` recording:
one `fixes-*.ndjson.gz` file, or a directory of them (the hour still being
written, `.part`, included, up to its last complete line). Each fix is kept
as a `polls.jsonl` row would be. The files are read one at a time, twice:
once to find each bus's last line, then to keep every fix of the buses last
on `--line`, the ones the along-line scoring picks. So a day of all London
need not fit in memory, the along-line scores are the same as from
`--polls`, and the free-space table covers those buses alone (its heading
says so).

For every bus it feeds fixes 0..k to a model and scores the prediction at fix k+1's
time against fix k+1, for horizons under 300 s. It prints n, median, p90
(`sorted[int(.9 * n)]`) and the median by horizon
bucket for:

- **Free space:** every bus, straight-line 2-D baselines (hold, constant
  velocity, smoothed speed).
- **Along the line:** the buses on `--line`, placed on core's `RouteLine`, with
  the same three baselines in one dimension (`HoldLastEstimator`,
  `ConstantVelocityEstimator`, `SmoothedSpeedEstimator`) and core's
  `KalmanAlongTrackEstimator`. Predictions where the next fix is more than
  50 m behind are skipped.

The baselines live in the lab, not in core: only the Kalman filter ships.

Each bus's straight-line models are measured in a local projection centred on
its own fixes. Core's Kalman filter resets itself after a backwards jump; the
baselines keep their history.

`DirectionRef` 1 is the outbound sequence file (true on route 73). Options:

| Option | Effect |
|---|---|
| `--matcher` | Place fixes with core's `MapMatcher`, `DirectionRef` as the hint, and report how that differs from taking `DirectionRef` as truth |
| `--kalman-q`, `--kalman-r` | Kalman acceleration noise density (m²/s³) and measurement sigma (m); default core's |
| `--tune` | Add a grid of Kalman q and r scored along the line |
| `--no-jump-reset` | Turn off the Kalman filter's reset after a fix more than 50 m behind its furthest position (the baselines never reset) |

The logic is in `lib/src/backtest/`, shared with the regression test.

## Backtest regression test

`test/backtest_regression_test.dart` runs the shipping Kalman filter with
core's default parameters along route 73 over `test/fixtures/`: the route 73
rows of the Sunday 6 December 2026 capture (09:48 to 09:58 UTC, 60 polls) and
route 73's two TfL sequences trimmed to their line strings. It fails if the
median error at the next fix rises above the recorded threshold, or if the
filter does worse than constant velocity. When core's estimator defaults
change, re-measure and update the threshold.

## Capture

```
dart run bustracker_lab capture --out <dir> [--duration 7d | --until 2026-12-14T10:00Z]
```

Polls BODS SIRI-VM for one operator (`--operator`, all London by default)
every `--bods-interval`, and TfL `/Line/{ids}/Arrivals` for every bus line
(or `--lines`), `--tfl-batch` lines to a request, in rounds spread evenly
across `--tfl-interval`, until `--duration`, `--until`, SIGINT or SIGTERM.
Alongside, the traffic context that cannot be fetched after the fact: TfL
road disruptions, bus line status and road corridor status every
`--tfl-status-interval`, and, with a TomTom key, TomTom incidents and flow
(see Traffic sources). Every `--route-snapshot-interval` (7 days; 0 for
none) it also fetches every bus line's TfL route sequence, both directions,
one request every 3 seconds between the other polls. `--help` lists every
option with its default, and the start line logs what is in use.

Environment variables, the only place it reads keys from:

| Variable | |
|---|---|
| `BODS_API_KEY` | Required. The same value as the server's `bodsApiKey` |
| `TFL_APP_KEY` | Optional; TfL works keyless at a lower rate limit. The same value as the server's `tflAppKey` |
| `TOMTOM_API_KEY` | Optional; without it no TomTom traffic is recorded |
| `CAPTURE_HEALTHCHECK_URL` | Optional; a healthchecks.io-style ping URL. Pinged with `/start` added at start, then as each hour closes: as it is if the hour recorded fixes, with `/fail` if not |

Keys and the ping URL are never logged or written: the keys themselves and
`api_key`, `app_key` and `key` query values are redacted from every line, and
no record holds a request URL.

Output, in `--out`, rotated on the UTC hour of our poll time:

- `fixes-2026-12-07T10.ndjson.gz`: one JSON object per new fix, written only
  when a vehicle's `RecordedAtTime` differs from the last one seen: `poll`
  (our time), `responseTs`, `vehicle` (`VehicleRef`, the registration plate,
  which is TfL's `vehicleId`), `line`, `lineRef`, `direction`, `operator`,
  `lat`, `lon`, `bearing`, `recordedAt`, `journey`, `origin`, `originName`,
  `originDeparture`, `destination`, `destinationName`. Absent fields are left
  out.
- `arrivals-2026-12-07T10.ndjson.gz`: one object per prediction, written only
  when its expected time changes for that vehicle, trip, line and stop:
  `poll`, `vehicle`, `naptan`, `line`, `direction`, `trip`, `expected`,
  `timeToStation`, `timestamp`, `read` (`timing.read`), `destination`.
- `routes-2026-12-07T10.ndjson.gz`: one object per bus line and direction of
  a route snapshot: `poll`, `line`, `direction`, `body` (TfL's
  `/Line/{id}/Route/Sequence/{direction}` answer).
- `routes-snapshot.json`: when the last finished route snapshot began and
  ended. The next is due `--route-snapshot-interval` after it began, so a
  restart does not fetch the routes again; a snapshot cut short by a restart
  runs again in full.
- The traffic files below, one record per item per poll.
- `manifest.ndjson`: one stats line per closed hour: polls ok and failed per
  feed, fixes, vehicles seen, arrivals, skipped rows, `sources` (requests ok
  and failed, records written and entries skipped for each traffic file
  kind), error counts by type, free bytes, whether the hour was paused, and
  the files written.

An open hour is `<name>.part`. Every poll is appended as its own gzip member
and synced, so a crash loses at most the poll being written; the next start
rewrites a left-over `.part` as a clean file of its complete lines. A closed
file is never written again; a restart within the same hour writes
`fixes-…T10.1.ndjson.gz`. One capture at a time may write to a directory: it
holds `.capture.lock` there, and a second one finds it held and exits 1 at
once, touching nothing.

BODS is polled on its own. TfL, TomTom and route requests take turns beside
it, so a slow answer from any of them never delays a BODS poll. An answer
still outstanding when the hour turns goes in the new hour's file.

Each hour it checks free space on the output filesystem, beside the polls
so a slow check never delays one; until the check answers, the hour goes by
the last one. Under `--min-free-gb` it logs once, writes no files and stops
polling for that hour, and checks again the next hour. If free space cannot
be read it does the same, with a warning every hour. `--min-free-gb 0` turns
the guard off.

BODS and arrivals errors back off exponentially from the poll interval to
`--max-backoff` (default 5 minutes), and each error type is logged at most
once a minute.

### Traffic sources

Each is its own file kind in the same hourly rotation, polled on slots fixed
to the clock (multiples of the interval since the epoch, so every 5 minutes
falls on :00, :05, ...). A failed request is counted in the manifest, logged
at most once an hour per error type, and not retried before the next slot:
a failing source costs no extra calls and never holds up BODS or arrivals,
and a restart never polls sooner than the schedule. They stop with the rest
when the disk floor pauses an hour. Every record starts with `poll`, our
time of the request; absent fields are left out.

- `road-disruptions-…`: TfL `/Road/all/Disruption`, every
  `--tfl-status-interval` (5 m): `id`, `category`, `subCategory`, `severity`,
  `ordinal`, `status`, `levelOfInterest`, `location`, `point` (`[lon, lat]`),
  `geometry` (the impact area as GeoJSON, `crs` dropped), `corridors`
  (`corridorIds`), `start`, `end`, `lastModified`, `currentUpdate`,
  `currentUpdateAt`, `comments` (both cut to 300 characters), `hasClosures`,
  `isProvisional`, `streets` (`name`, `closure`, `directions`, `lines`: each
  segment's `[[lon, lat], ...]`), `disruptionLines` (`isDiversion`,
  `geometry`, `start`, `end`, `startTime`, `endTime`) and `schedules`
  (`start`, `end`).
- `bus-line-status-…`: TfL `/Line/Mode/bus/Status`, every 5 m, one record per
  bus line (about 680): `line`, `modified`, `statuses`, each with
  `severity`, `description`, `reason` (cut to 1,000 characters),
  `diversion` (true when the reason or disruption text mentions a
  diversion; derived by us), `validity` (`from`, `to`, `isNow`) and, from
  its disruption, `category`, `type`, `closureText`, `disruption` (its
  description, only when it differs from the reason), `disruptionCreated`,
  `disruptionUpdated`.
- `road-status-…`: TfL `/Road`, every 5 m, one record per corridor (24):
  `id`, `name`, `group`, `severity`, `description`, `bounds`
  (`[[lon, lat], [lon, lat]]`), `aggregationStart`, `aggregationEnd`.
- `traffic-incidents-…`: TomTom Incident Details v5 for Greater London's
  bounding box, present incidents, every `--tomtom-incidents-interval`
  (30 m): `id`, `category` (`iconCategory`), `magnitude`
  (`magnitudeOfDelay`), `events` (`code`, `description`, `category`),
  `start`, `end`, `from`, `to`, `lengthM`, `delayS`, `roads`
  (`roadNumbers`), `timeValidity`, `probability`, `reports`, `lastReport`,
  `geometry` (GeoJSON).
- `traffic-flow-…`: TomTom Flow Segment Data v4 (absolute, zoom 16, km/h) at
  each of the 20 points in `trafficSamplePoints`
  (`lib/src/capture/traffic_records.dart`), every
  `--tomtom-flow-interval` (75 m): `point` (its name), `lat`, `lon` (the
  point asked about), `frc`, `currentSpeed`, `freeFlowSpeed`,
  `currentTravelTime`, `freeFlowTravelTime`, `confidence`, `roadClosure`,
  `segment` (the matched segment, `[[lon, lat], ...]`).

TfL adds 3 calls every 5 minutes, 864 a day, on the same key as arrivals.
TomTom's free tier is monthly per API (docs.tomtom.com/pricing, December
2026): 2,500 Incident Details and 20,000 Flow Segment Data requests. The
defaults use about 60% of each over a 31-day month: 48 incident calls a day
(1,488 a month) and 20 points every 75 minutes, about 384 flow calls a day
(11,904 a month). The start line logs the calls a day for the intervals in
use. Shorter intervals spend the month's allowance faster. The TfL traffic
files come to about 15 MB a day gzipped (December 2026 volumes), TomTom's
less.

Allow about 1 GB of disk a day with every source on; nothing prunes it. A
10-minute Sunday-morning capture ran at about 330 MB a day of fixes (6.7
million a day at ~49 bytes each gzipped) and about 100 MB a day of arrivals,
and weekdays bring more of both.

### Running it on a server

Build a Linux binary (this cross-compiles from Windows and macOS too):

```
dart compile exe --target-os linux --target-arch x64 bin/bustracker_lab.dart -o build/bustracker_lab
```

Copy it to `/opt/bustracker/capture/bustracker_lab`, create
`/opt/bustracker/capture.env` (owned by `deploy`, mode 600) with
`BODS_API_KEY=` and optionally `TFL_APP_KEY=`, `TOMTOM_API_KEY=` and
`CAPTURE_HEALTHCHECK_URL=`, and install the unit from the repo root:

```
sudo cp deploy/capture/bustracker-capture.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now bustracker-capture
journalctl -u bustracker-capture -f
```

The unit runs as `deploy`, always restarts, and stops with SIGTERM, which
closes the open hour.
