# London Bus Tracker

London Bus Tracker is a live map of London's buses. Tap a stop to see what is
due there, or tap a bus to see where it is on its route and which stops it has
left to call at. I made it for standing at a stop and deciding whether to wait
or walk.

It runs at [londonbustracker.co.uk](https://londonbustracker.co.uk) in any
modern browser, with no account needed. The same code builds an Android app.

Bus positions come from the Bus Open Data Service (BODS) and arrival times from
Transport for London's API. The server matches the two by number plate, so an
arrival at your stop is tied to the bus on the map. Each bus shows the age of
its last GPS fix, and the app marks buses that have stopped moving, buses
running together, long gaps in a route and buses that finish before your stop.

This project is not affiliated with or endorsed by Transport for London.
`bustracker` is its code name.

## How it works

```
BODS GPS ──┐                                    ┌── web app
           ├── bustracker_server ── WebSocket ──┤
TfL API  ──┘                                    └── Android app
```

The server only asks BODS for positions while somebody has the map open. It
places each fix on the bus's route and streams the changes for the part of the
map on screen. GPS fixes are several seconds old when they arrive and come at
uneven intervals, so the app works out where the bus should be by now, moves it
along the route at that pace, and corrects it when the next fix comes in.

## Packages

The repo is a Dart pub workspace.

| Package | What it is |
|---|---|
| [`bustracker_core`](bustracker_core) | Geometry, map matching, position estimates and the rules for marking buses, in plain Dart. The server, the app and the lab all use it |
| [`bustracker_server`](bustracker_server) | The [Serverpod](https://serverpod.dev) server: feeds, live stream, arrivals, search, rate limits and health alerts |
| [`bustracker_client`](bustracker_client) | The client Serverpod generates from the server |
| [`bustracker_flutter`](bustracker_flutter) | The Flutter app, built with [Stacked](https://stacked.filledstacks.com) |
| [`bustracker_lab`](bustracker_lab) | A command line for recording the feeds, testing the position estimates against recordings, and load testing |

## Docs

- [Local setup](docs/local-setup.md): run the server, the app and the checks
- [Engineering rules](docs/engineering-rules.md): tests, imports, generated
  code, migrations and secrets
- [Deployment](docs/deployment.md): how production is set up and released
- [Streaming check](docs/streaming-check.md): test the live stream through the
  production proxy

## Licence

The code is under the [PolyForm Noncommercial License 1.0.0](LICENSE.md). You
can use, change and share it for any noncommercial purpose. For commercial use,
write to <hello@heinrich.dev>.

The bundled Roboto fonts are under the Apache License 2.0.

## Data

- Bus positions: [Bus Open Data Service](https://www.bus-data.dft.gov.uk/),
  Department for Transport, under the
  [Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/)
- Arrivals, stops, routes, line status and traffic cameras: powered by TfL Open
  Data. Contains OS data © Crown copyright and database rights. Geomni UK Map
  data © and database rights
- Map: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors,
  © [OpenMapTiles](https://openmaptiles.org/)
