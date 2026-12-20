# Pre-rendered map tiles

The app's Daylight and Night map styles, rendered ahead of time into ordinary
512 px WebP tiles so the phone only decodes images instead of drawing vector
tiles while the map pans.

```
OSM extract (Geofabrik, England)
  -> Planetiler, OpenMapTiles profile  -> bustracker.mbtiles (vector, z0-14)
  -> tileserver-gl (MapLibre Native) with the app's styles
  -> <out>/v1/{light,dark}/{z}/{x}/{y}.webp + <out>/v1/manifest.json
```

Everything heavy runs in Docker, with pinned images. The host needs Docker,
curl, Python 3.8+ (standard library only) and bash: Git Bash on Windows, or
any Linux.

## Files

| File | What it does |
|---|---|
| `build.sh` | The whole pipeline, step by step. Each step is skipped when its result is already current |
| `rewrite_styles.py` | Copies `bustracker_flutter/assets/map/{daylight,night}.json` into render styles: local MBTiles source, glyphs, `Roboto Regular` for labels. Writes the tileserver-gl `config.json` |
| `render_tiles.py` | The coverage (zoom bands), the Planetiler bounds, the concurrent resumable bulk render, and the manifest |

## Coverage

| Band | Box (lon, lat) | Zooms |
|---|---|---|
| Greater London plus a margin | −0.60 to 0.35, 51.25 to 51.75 | 10–16 |
| The app's wider service area | −1.3 to 1.0, 50.9 to 52.1 | 8–13 |
| Inner London, fare zones 1 and 2 | −0.26 to 0.06, 51.45 to 51.575 | 17 |

Outside inner London the app over-zooms z16 past zoom 16. The inner London
box reaches 51.575 north, not 51.57, to take in Manor House, the most
northerly Zone 2 station. The app holds the same box as
`MapStyleService.detailCoverage`; change the two together. The vector data is
z0–14, the same as OpenFreeMap, so z15 to z17 are over-zoomed vector data
too: MapLibre draws them at full resolution, with labels at their usual size.
The bands are set in `BANDS` in `render_tiles.py`; the Planetiler bounds
follow from them.

## Build

From the repo root, in Git Bash or on Linux:

```sh
TILES_WORK=/path/to/tiles-work bash deploy/tiles/build.sh
```

`TILES_WORK` holds the downloads (about 2.7 GB: the England extract,
Planetiler's water polygons, lake centrelines and Natural Earth, the fonts
zip), the MBTiles and the render styles.
Without it they go to `deploy/tiles/data/`, which is git-ignored. The tiles go
to `$TILES_WORK/out` unless `TILES_OUT` says otherwise. Other settings are
listed at the top of `build.sh`.

Render part of the zoom range first, then the rest:

```sh
TILES_ZOOMS=8-15 bash deploy/tiles/build.sh
TILES_ZOOMS=16-17 bash deploy/tiles/build.sh
```

Each run ends by rewriting the manifest from the tiles on disk.

### Stopping and resuming

Stop it at any time and run the same command again. A tile already on disk is
skipped, and each tile is written to a `.part` file first, so a stopped run
never leaves half a tile behind.

### Monthly rebuild

```sh
TILES_FRESH=1 TILES_WORK=/path/to/tiles-work bash deploy/tiles/build.sh
```

`build.sh` downloads the England extract only when Geofabrik has a newer one,
and rebuilds the MBTiles only when the extract is newer than it. A rebuild
also fetches Planetiler's water polygons, lake centrelines and Natural Earth
again if they have changed.
`TILES_FRESH=1` deletes the previous render first. Without it, a run against
new data or changed styles stops with a message rather than mixing old and new
tiles in one folder. (The output records the MBTiles and styles it was drawn
from in `<out>/.render-stamp`.)

## Output

```
<out>/v1/light/{z}/{x}/{y}.webp
<out>/v1/dark/{z}/{x}/{y}.webp
<out>/v1/manifest.json
```

XYZ scheme (y counts down from the north), 512×512 px, the @2x of a 256 px
tile. `manifest.json` has the bands, the bounds and tile range of each zoom,
the tile count and bytes per style and zoom, the build date, the inputs, and
the attribution. Upload `<out>/v1/` as it is.

## Attribution

The tiles are drawn from OpenStreetMap data (ODbL) in the OpenMapTiles schema
(CC-BY 4.0), so the map must show "© OpenMapTiles © OpenStreetMap
contributors". OpenFreeMap is no longer involved once the app uses these
tiles, so its credit can go.

## Notes

- **Zoom convention.** The app (vector_map_tiles, `TileOffset.DEFAULT`)
  draws the style at the flutter_map zoom over 256 px data tiles of that zoom.
  MapLibre draws a 256 px raster tile at zoom z with the style at z − 1 and
  512 px data tiles. `rewrite_styles.py` therefore moves every zoom in the
  style down by one and reads the source as 256 px tiles, so tile z here shows
  the same roads, widths and labels as the app at zoom z. Without this,
  everything appears one zoom level late. If the app's layer ever moves to
  `TileOffset.mapbox`, drop the shift (`ZOOM_SHIFT = 0`, no `tileSize`).
- **Fonts.** The styles name no font, so the app draws labels in the platform
  default, Roboto on Android. The render uses `Roboto Regular` glyphs from
  [openmaptiles/fonts](https://github.com/openmaptiles/fonts) v2.0. Glyph
  rendering and label placement are MapLibre's, not Flutter's, so labels sit
  slightly differently from the vector map.
- **Labels at tile edges.** tileserver-gl renders in MapLibre's tile mode,
  which places labels that cross a tile edge the same way in both tiles.
- **Sprites.** The styles use no icons or patterns; `rewrite_styles.py` stops
  if one appears, because the pipeline would need a sprite first.
- **Ports.** The tileserver binds `127.0.0.1:8188` for the length of the run
  and is removed at the end, even on failure.
