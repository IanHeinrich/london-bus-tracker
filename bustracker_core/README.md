# bustracker_core

The pure Dart logic shared by the server, the app and the lab. One
implementation means a model is scored by the backtest with exactly the code
that ships.

| Folder | What it holds |
|---|---|
| `geo/` | Points, distances, projections and lines |
| `matching/` | Placing a GPS fix on a route |
| `estimation/` | Along-route position and speed estimators |
| `tracking/` | Following a vehicle over time, and the stale, off-route, stuck and ends-early flags |
| `headways/` | Bunching and gaps between a route's buses, and between arrivals at a stop |
| `display/` | Where the app draws a bus between fixes, and how it corrects |
| `drawing/` | Route lines ready to draw: simplified, bundled where they share a road, and offset side by side |
| `eta/` | Arrival time maths |
| `cameras/` | Which way a traffic camera faces along a route |

**No Flutter or Serverpod imports, ever.** This package must stay usable from
all three, so it depends on neither.

    dart analyze --fatal-infos
    dart test
