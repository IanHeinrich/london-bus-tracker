#!/usr/bin/env bash
# Builds the map's raster tiles: OSM extract -> OpenMapTiles vector MBTiles
# (Planetiler) -> 512 px WebP tiles of the app's Daylight and Night styles
# (tileserver-gl) -> <out>/v1/{light,dark}/{z}/{x}/{y}.webp + manifest.json.
#
# Runs in Git Bash on Windows and in bash on Linux. Needs Docker, curl and
# Python 3.8+. Safe to stop and run again: downloads, the vector build and
# finished tiles are all reused. See README.md for the monthly rebuild.
#
# Settings (environment):
#   TILES_WORK     downloads and intermediates   (default: deploy/tiles/data)
#   TILES_OUT      the finished tiles            (default: $TILES_WORK/out)
#   TILES_ZOOMS    zoom range to render, e.g. 10-15 (default: all)
#   TILES_FRESH=1  delete the rendered tiles first (needed after new data)
#   TILES_WORKERS  concurrent tile requests      (default: 24)
#   TILES_PORT     local tileserver port         (default: 8188)
#   TILES_QUALITY  WebP quality                  (default: 80)
#   TILES_JAVA_HEAP  Planetiler heap             (default: 8g)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
WORK="${TILES_WORK:-$HERE/data}"
OUT="${TILES_OUT:-$WORK/out}"
ZOOMS="${TILES_ZOOMS:-all}"
WORKERS="${TILES_WORKERS:-24}"
PORT="${TILES_PORT:-8188}"
QUALITY="${TILES_QUALITY:-80}"
JAVA_HEAP="${TILES_JAVA_HEAP:-8g}"

# Pinned so a monthly rebuild changes only the data.
PLANETILER_IMAGE="ghcr.io/onthegomap/planetiler:0.11.0"
TILESERVER_IMAGE="maptiler/tileserver-gl:v5.7.0"
OSM_URL="https://download.geofabrik.de/europe/united-kingdom/england-latest.osm.pbf"
FONTS_URL="https://github.com/openmaptiles/fonts/releases/download/v2.0/v2.0.zip"
FONT="Roboto Regular"
CONTAINER="bustracker-tiles-render"

PBF="$WORK/sources/england-latest.osm.pbf"
MBTILES="$WORK/mbtiles/bustracker.mbtiles"
RENDER="$WORK/render"

log() { printf '\n== %s\n' "$*"; }

# Docker and Python on Windows need C:/... paths; elsewhere a no-op.
host_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi
}

# Git Bash rewrites /data-style arguments into Windows paths; stop it for docker.
dkr() { MSYS_NO_PATHCONV=1 docker "$@"; }

# On Linux run the containers as the caller so the files they write stay theirs.
DOCKER_USER=()
case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) ;;
  *) DOCKER_USER=(--user "$(id -u):$(id -g)") ;;
esac

PY=""
for candidate in python3 python; do
  if "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1; then
    PY="$candidate"
    break
  fi
done
[ -n "$PY" ] || { echo "Python 3.8+ not found" >&2; exit 1; }
command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }

mkdir -p "$WORK/sources" "$WORK/mbtiles" "$WORK/tmp" "$RENDER/fonts" "$OUT"

# 1. OSM extract. -z only downloads when Geofabrik has a newer one.
log "OSM extract"
curl_args=(-fL --retry 3 --progress-bar -R -o "$PBF.part" -w '%{http_code}')
[ -f "$PBF" ] && curl_args+=(-z "$PBF")
code="$(curl "${curl_args[@]}" "$OSM_URL")"
if [ "$code" = 200 ]; then
  mv "$PBF.part" "$PBF"
  echo "downloaded $(du -h "$PBF" | cut -f1)"
else
  rm -f "$PBF.part"
  echo "already current (HTTP $code)"
fi
OSM_DATE="$(date -u -r "$PBF" +%Y-%m-%d)"

# 2. Glyphs for the font the app draws labels with.
log "Fonts"
if [ ! -f "$RENDER/fonts/$FONT/0-255.pbf" ]; then
  zip="$WORK/sources/openmaptiles-fonts-v2.0.zip"
  [ -f "$zip" ] || curl -fL --retry 3 --progress-bar -o "$zip" "$FONTS_URL"
  "$PY" -I -c '
import sys, zipfile
src, dest, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(src) as z:
    names = [n for n in z.namelist() if n.startswith(prefix) and n.endswith(".pbf")]
    if not names:
        sys.exit("no " + prefix + " glyphs in " + src)
    z.extractall(dest, names)
print(len(names), "glyph ranges")
' "$(host_path "$zip")" "$(host_path "$RENDER/fonts")" "$FONT/"
else
  echo "$FONT glyphs present"
fi

# 3. Vector tiles, OpenMapTiles schema, covering every rendered tile.
log "Vector tiles"
if [ ! -f "$MBTILES" ] || [ "$PBF" -nt "$MBTILES" ]; then
  bounds="$("$PY" "$(host_path "$HERE/render_tiles.py")" bounds)"
  echo "bounds $bounds"
  dkr run --rm "${DOCKER_USER[@]}" \
    -e JAVA_TOOL_OPTIONS="-Xmx$JAVA_HEAP" \
    -v "$(host_path "$WORK"):/data" \
    "$PLANETILER_IMAGE" openmaptiles \
    --osm-path=/data/sources/england-latest.osm.pbf \
    --download-dir=/data/sources \
    --refresh-water-polygons --refresh-lake-centerlines --refresh-natural-earth \
    --tmpdir=/data/tmp \
    --bounds="$bounds" \
    --output=/data/mbtiles/next.mbtiles --force
  mv "$WORK/mbtiles/next.mbtiles" "$MBTILES"
else
  echo "$(basename "$MBTILES") is newer than the extract"
fi

# 4. Render styles and tileserver config from the app's styles.
log "Styles"
"$PY" "$(host_path "$HERE/rewrite_styles.py")" \
  "$(host_path "$REPO/bustracker_flutter/assets/map")" "$(host_path "$RENDER")" --quality "$QUALITY"
STAMP="mbtiles $(stat -c '%s %Y' "$MBTILES"); styles $(cat "$RENDER"/styles/*.json "$RENDER/config.json" | sha256sum | cut -c1-16)"

# 5. Local tileserver.
log "Tileserver on 127.0.0.1:$PORT"
dkr rm -f "$CONTAINER" >/dev/null 2>&1 || true
if [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/" || true)" != 000 ]; then
  echo "something already answers on port $PORT; set TILES_PORT" >&2
  exit 1
fi
dkr run -d --name "$CONTAINER" "${DOCKER_USER[@]}" \
  -p "127.0.0.1:$PORT:8080" \
  -v "$(host_path "$RENDER"):/data" \
  -v "$(host_path "$WORK/mbtiles"):/data/mbtiles" \
  "$TILESERVER_IMAGE" --config /data/config.json >/dev/null
trap 'dkr rm -f "$CONTAINER" >/dev/null 2>&1 || true' EXIT
for _ in $(seq 1 90); do
  if curl -sf -o /dev/null "http://127.0.0.1:$PORT/health"; then break; fi
  sleep 2
done
curl -sf -o /dev/null "http://127.0.0.1:$PORT/health" || {
  dkr logs "$CONTAINER" | tail -30 >&2
  echo "tileserver did not come up" >&2
  exit 1
}

# 6. Render.
log "Render ($ZOOMS)"
fresh=()
[ "${TILES_FRESH:-0}" = 1 ] && fresh=(--fresh)
"$PY" "$(host_path "$HERE/render_tiles.py")" render \
  --server "http://127.0.0.1:$PORT" \
  --out "$(host_path "$OUT")" \
  --stamp "$STAMP" \
  --zooms "$ZOOMS" \
  --workers "$WORKERS" \
  "${fresh[@]}"

# 7. Manifest.
log "Manifest"
complete=()
[ "$ZOOMS" = all ] && complete=(--require-complete)
"$PY" "$(host_path "$HERE/render_tiles.py")" manifest \
  --out "$(host_path "$OUT")" \
  "${complete[@]}" \
  --info "osm_extract=$OSM_URL" \
  --info "osm_extract_date=$OSM_DATE" \
  --info "vector_tiles=$PLANETILER_IMAGE (OpenMapTiles profile, maxzoom 14)" \
  --info "renderer=$TILESERVER_IMAGE" \
  --info "font=$FONT (openmaptiles/fonts v2.0)" \
  --info "webp_quality=$QUALITY" \
  --info "styles=bustracker_flutter/assets/map/{daylight,night}.json" \
  --info "repo_commit=$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo unknown)"

log "Done: $OUT/v1"
