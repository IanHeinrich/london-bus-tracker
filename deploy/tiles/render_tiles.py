"""Bulk-renders the map's raster tiles from a running tileserver-gl, and writes
the manifest.

Subcommands:
  bounds    print the lon/lat box the vector data must cover, as
            minLon,minLat,maxLon,maxLat (Planetiler's --bounds)
  render    fetch every tile in the coverage from the tileserver; resumable,
            a tile already on disk is skipped
  manifest  write <out>/v1/manifest.json from the tiles on disk

Standard library only, so it runs on any Python 3.8+.
"""

import argparse
import concurrent.futures
import datetime
import http.client
import json
import math
import os
import pathlib
import shutil
import sys
import threading
import time
import urllib.parse

VERSION = "v1"
STYLES = ("light", "dark")

# The zoom bands (bbox is minLon, minLat, maxLon, maxLat). Zoom 17 covers
# only inner London (fare zones 1 and 2); elsewhere the app over-zooms z16.
BANDS = (
    {"name": "greater-london", "bbox": (-0.60, 51.25, 0.35, 51.75), "minzoom": 10, "maxzoom": 16},
    {"name": "service-area", "bbox": (-1.3, 50.9, 1.0, 52.1), "minzoom": 8, "maxzoom": 13},
    {"name": "inner-london", "bbox": (-0.26, 51.45, 0.06, 51.575), "minzoom": 17, "maxzoom": 17},
)

ATTRIBUTION = {
    "text": "© OpenMapTiles © OpenStreetMap contributors",
    "sources": [
        {
            "name": "OpenStreetMap contributors",
            "license": "ODbL-1.0",
            "url": "https://www.openstreetmap.org/copyright",
        },
        {
            "name": "OpenMapTiles",
            "license": "CC-BY-4.0 (vector tile schema)",
            "url": "https://openmaptiles.org/",
        },
    ],
}


def lon_to_x(lon, z):
    return int(math.floor((lon + 180.0) / 360.0 * (1 << z)))


def lat_to_y(lat, z):
    rad = math.radians(lat)
    return int(math.floor((1.0 - math.asinh(math.tan(rad)) / math.pi) / 2.0 * (1 << z)))


def x_to_lon(x, z):
    return x / (1 << z) * 360.0 - 180.0


def y_to_lat(y, z):
    return math.degrees(math.atan(math.sinh(math.pi * (1.0 - 2.0 * y / (1 << z)))))


def band_ranges(band, z):
    w, s, e, n = band["bbox"]
    return (lon_to_x(w, z), lon_to_x(e, z)), (lat_to_y(n, z), lat_to_y(s, z))


def tiles_by_zoom(zooms=None):
    """{z: sorted [(x, y)]} for the union of the bands, optionally one zoom range."""
    out = {}
    for band in BANDS:
        for z in range(band["minzoom"], band["maxzoom"] + 1):
            if zooms and not (zooms[0] <= z <= zooms[1]):
                continue
            (x0, x1), (y0, y1) = band_ranges(band, z)
            cells = out.setdefault(z, set())
            for x in range(x0, x1 + 1):
                for y in range(y0, y1 + 1):
                    cells.add((x, y))
    return {z: sorted(out[z]) for z in sorted(out)}


def tile_bounds(x0, y0, x1, y1, z):
    """minLon, minLat, maxLon, maxLat of the tiles x0..x1, y0..y1 inclusive."""
    return (
        round(x_to_lon(x0, z), 6),
        round(y_to_lat(y1 + 1, z), 6),
        round(x_to_lon(x1 + 1, z), 6),
        round(y_to_lat(y0, z), 6),
    )


def parse_zooms(text):
    if not text or text == "all":
        return None
    lo, _, hi = text.partition("-")
    return int(lo), int(hi or lo)


def tile_path(out, style, z, x, y):
    return out / VERSION / style / str(z) / str(x) / f"{y}.webp"


def cmd_bounds(_args):
    # The coarsest tiles of each band reach furthest past its bbox; the data has
    # to cover all of them or edge tiles render half empty.
    boxes = []
    for band in BANDS:
        z = band["minzoom"]
        (x0, x1), (y0, y1) = band_ranges(band, z)
        boxes.append(tile_bounds(x0, y0, x1, y1, z))
    w = min(b[0] for b in boxes)
    s = min(b[1] for b in boxes)
    e = max(b[2] for b in boxes)
    n = max(b[3] for b in boxes)
    print(f"{w:.4f},{s:.4f},{e:.4f},{n:.4f}")


def check_stamp(out, stamp, fresh):
    """Refuses to mix tiles from different data or styles in one output."""
    stamp_file = out / ".render-stamp"
    if fresh:
        shutil.rmtree(out / VERSION, ignore_errors=True)
        stamp_file.unlink(missing_ok=True)
    if stamp_file.exists():
        previous = stamp_file.read_text(encoding="utf-8").strip()
        if previous != stamp:
            sys.exit(
                f"{out} holds tiles rendered from other data or styles\n"
                f"  on disk: {previous}\n  now:     {stamp}\n"
                "Rerun with --fresh (build.sh: TILES_FRESH=1) to start over."
            )
    out.mkdir(parents=True, exist_ok=True)
    stamp_file.write_text(stamp + "\n", encoding="utf-8", newline="\n")


_local = threading.local()


def _connection(server):
    """One keep-alive connection per worker thread. A new connection per tile
    runs Windows out of ephemeral ports within minutes (WinError 10048)."""
    conn = getattr(_local, "conn", None)
    if conn is None:
        parts = urllib.parse.urlsplit(server)
        conn = http.client.HTTPConnection(parts.hostname, parts.port or 80, timeout=120)
        _local.conn = conn
    return conn


def _drop_connection():
    conn = getattr(_local, "conn", None)
    if conn is not None:
        conn.close()
        _local.conn = None


def fetch(server, path, attempts=4):
    delay = 2.0
    for attempt in range(1, attempts + 1):
        try:
            conn = _connection(server)
            conn.request("GET", path)
            response = conn.getresponse()
            body = response.read()
            if response.status != 200:
                raise ValueError(f"HTTP {response.status}")
            if body[:4] != b"RIFF" or body[8:12] != b"WEBP":
                raise ValueError("response is not a WebP image")
            return body
        except (http.client.HTTPException, OSError, ValueError) as error:
            _drop_connection()
            if attempt == attempts:
                raise RuntimeError(f"{server}{path}: {error}") from error
            time.sleep(delay)
            delay *= 2


def cmd_render(args):
    out = pathlib.Path(args.out)
    check_stamp(out, args.stamp, args.fresh)
    styles = args.styles.split(",")
    by_zoom = tiles_by_zoom(parse_zooms(args.zooms))
    jobs = [
        (style, z, x, y)
        for z, cells in by_zoom.items()
        for x, y in cells
        for style in styles
    ]
    total = len(jobs)
    lock = threading.Lock()
    counts = {"rendered": 0, "skipped": 0, "failed": 0, "bytes": 0}
    failures = []
    started = time.monotonic()
    last_report = [started]

    def report(final=False):
        done = counts["rendered"] + counts["skipped"] + counts["failed"]
        elapsed = time.monotonic() - started
        rate = counts["rendered"] / elapsed if elapsed else 0.0
        left = (total - done) / rate if rate else 0.0
        print(
            f"{'done' if final else 'progress'}: {done}/{total} "
            f"(rendered {counts['rendered']}, skipped {counts['skipped']}, "
            f"failed {counts['failed']}) {rate:.1f} tiles/s, "
            f"elapsed {elapsed / 60:.1f} min, eta {left / 60:.1f} min",
            flush=True,
        )

    def work(job):
        style, z, x, y = job
        path = tile_path(out, style, z, x, y)
        if path.exists() and path.stat().st_size > 0:
            outcome, size = "skipped", 0
        else:
            try:
                body = fetch(args.server, f"/styles/{style}/{z}/{x}/{y}@2x.webp")
            except RuntimeError as error:
                with lock:
                    failures.append(str(error))
                outcome, size = "failed", 0
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                part = path.with_suffix(".webp.part")
                part.write_bytes(body)
                os.replace(part, path)
                outcome, size = "rendered", len(body)
        with lock:
            counts[outcome] += 1
            counts["bytes"] += size
            now = time.monotonic()
            if now - last_report[0] >= 30:
                last_report[0] = now
                report()

    zooms = f"z{min(by_zoom)}-{max(by_zoom)}" if by_zoom else "nothing"
    print(f"rendering {total} tiles ({zooms}, styles {', '.join(styles)}) with {args.workers} workers", flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        for _ in pool.map(work, jobs):
            pass
    report(final=True)
    print(f"rendered {counts['bytes'] / 1e6:.1f} MB in {(time.monotonic() - started) / 60:.1f} min")
    if failures:
        for failure in failures[:20]:
            print(f"failed: {failure}", file=sys.stderr)
        sys.exit(f"{len(failures)} tiles failed; rerun to retry them")


def cmd_manifest(args):
    out = pathlib.Path(args.out)
    by_zoom = tiles_by_zoom()
    zooms = {}
    styles = {style: {"tiles": 0, "bytes": 0, "missing": 0, "zooms": {}} for style in STYLES}
    for z, cells in by_zoom.items():
        xs = [x for x, _ in cells]
        ys = [y for _, y in cells]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        zooms[str(z)] = {
            "bounds": tile_bounds(x0, y0, x1, y1, z),
            "x": [x0, x1],
            "y": [y0, y1],
            "tiles": len(cells),
        }
        for style in STYLES:
            count = size = missing = 0
            for x, y in cells:
                path = tile_path(out, style, z, x, y)
                if path.exists():
                    count += 1
                    size += path.stat().st_size
                else:
                    missing += 1
            entry = styles[style]
            entry["zooms"][str(z)] = {"tiles": count, "bytes": size}
            entry["tiles"] += count
            entry["bytes"] += size
            entry["missing"] += missing
    build = dict(item.split("=", 1) for item in args.info)
    manifest = {
        "version": VERSION,
        "built": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
        "url_template": VERSION + "/{style}/{z}/{x}/{y}.webp",
        "scheme": "xyz",
        "format": "webp",
        "tile_size": 512,
        "pixel_ratio": 2,
        "minzoom": min(by_zoom),
        "maxzoom": max(by_zoom),
        "bands": [
            {
                "name": b["name"],
                "bbox": list(b["bbox"]),
                "minzoom": b["minzoom"],
                "maxzoom": b["maxzoom"],
            }
            for b in BANDS
        ],
        "zooms": zooms,
        "styles": styles,
        "build": build,
        "attribution": ATTRIBUTION,
    }
    path = out / VERSION / "manifest.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print(f"manifest written to {path}")
    for style, entry in styles.items():
        print(f"  {style}: {entry['tiles']} tiles, {entry['bytes'] / 1e6:.1f} MB, {entry['missing']} missing")
    if args.require_complete and any(entry["missing"] for entry in styles.values()):
        sys.exit("some tiles are missing; rerun the render")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("bounds").set_defaults(func=cmd_bounds)

    render = sub.add_parser("render")
    render.add_argument("--server", required=True, help="tileserver-gl base URL")
    render.add_argument("--out", required=True)
    render.add_argument("--stamp", required=True, help="identifies the data and styles")
    render.add_argument("--styles", default=",".join(STYLES))
    render.add_argument("--zooms", default="all", help="e.g. 10-15; default all")
    render.add_argument("--workers", type=int, default=16)
    render.add_argument("--fresh", action="store_true", help="delete the output first")
    render.set_defaults(func=cmd_render)

    manifest = sub.add_parser("manifest")
    manifest.add_argument("--out", required=True)
    manifest.add_argument("--require-complete", action="store_true", help="fail if any tile is missing")
    manifest.add_argument("--info", action="append", default=[], help="KEY=VALUE for the build block")
    manifest.set_defaults(func=cmd_manifest)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
