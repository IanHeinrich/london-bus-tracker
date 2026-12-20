"""Turns the app's map styles into styles tileserver-gl renders from local data.

The app's Daylight and Night styles (bustracker_flutter/assets/map/) are the
source of truth. This copies them with these changes and nothing else:

- the one source points at the locally built MBTiles instead of OpenFreeMap;
- glyphs come from the fonts folder tileserver-gl serves;
- every text layer without a text-font gets Roboto Regular, which is what the
  app draws with on Android (the styles name no font, so Flutter uses the
  platform default). MapLibre would otherwise fall back to Open Sans.
- every zoom in the style moves down by one, and the source is read as 256 px
  tiles. vector_map_tiles (TileOffset.DEFAULT) draws the style at the
  flutter_map zoom over 256 px tiles of that zoom; MapLibre draws a 256 px
  raster tile at zoom z with the style at z - 1 and 512 px data tiles of
  z - 1. The shift and the tile size make tile z look as it does in the app.

It also writes the tileserver-gl config.json next to the styles.

Usage: python rewrite_styles.py <app_style_dir> <render_dir> [--quality 80]
"""

import argparse
import json
import pathlib
import sys

# Output name -> app asset. The output names are the URL path segments.
STYLES = {"light": "daylight.json", "dark": "night.json"}
SOURCE = "openmaptiles"
FONT = "Roboto Regular"
MBTILES = "bustracker.mbtiles"
ZOOM_SHIFT = -1


def shift_zoom(value, where):
    """Moves every zoom stop in a style value by ZOOM_SHIFT."""
    if isinstance(value, dict):
        if "stops" in value and "property" not in value:
            return {**value, "stops": [[z + ZOOM_SHIFT, v] for z, v in value["stops"]]}
        if "stops" in value:
            sys.exit(f"{where}: zoom-and-property functions are not handled; extend shift_zoom")
        return {key: shift_zoom(item, where) for key, item in value.items()}
    if not isinstance(value, list):
        return value
    if value == ["zoom"]:
        sys.exit(f"{where}: ['zoom'] used outside interpolate or step; extend shift_zoom")
    if value and value[0] in ("interpolate", "interpolate-hcl", "interpolate-lab") and value[2] == ["zoom"]:
        stops = value[3:]
        shifted = []
        for i in range(0, len(stops), 2):
            shifted += [stops[i] + ZOOM_SHIFT, shift_zoom(stops[i + 1], where)]
        return value[:3] + shifted
    if value and value[0] == "step" and value[1] == ["zoom"]:
        out = ["step", ["zoom"], shift_zoom(value[2], where)]
        for i in range(3, len(value), 2):
            out += [value[i] + ZOOM_SHIFT, shift_zoom(value[i + 1], where)]
        return out
    return [shift_zoom(item, where) for item in value]


def rewrite(style, name):
    sources = style.get("sources", {})
    if list(sources) != [SOURCE]:
        sys.exit(f"{name}: expected exactly one source named {SOURCE!r}, got {list(sources)}")
    if "sprite" in style:
        sys.exit(f"{name}: the style references a sprite; add it to the render pipeline first")
    out = dict(style)
    out["sources"] = {
        SOURCE: {"type": "vector", "url": "mbtiles://{" + SOURCE + "}", "tileSize": 256}
    }
    out["glyphs"] = "{fontstack}/{range}.pbf"
    layers = []
    for original in out["layers"]:
        where = f"{name} layer {original['id']!r}"
        layer = {key: shift_zoom(value, where) for key, value in original.items()}
        for key in ("minzoom", "maxzoom"):
            if key in layer:
                layer[key] = max(0, layer[key] + ZOOM_SHIFT)
        layers.append(layer)
        layout = layer.get("layout", {})
        paint = layer.get("paint", {})
        if "icon-image" in layout or any(k.endswith("-pattern") for k in paint):
            sys.exit(f"{name}: layer {layer['id']!r} needs sprite images; add a sprite first")
        if layer["type"] == "symbol" and "text-field" in layout:
            layout.setdefault("text-font", [FONT])
    out["layers"] = layers
    return out


def config(quality):
    return {
        "options": {
            "paths": {
                "root": "/data",
                "fonts": "fonts",
                "styles": "styles",
                "mbtiles": "mbtiles",
            },
            "formatOptions": {"webp": {"quality": quality}},
            "maxScaleFactor": 2,
            # One pool per scale; only @2x is used, so make that one large.
            "minRendererPoolSizes": [2, 16],
            "maxRendererPoolSizes": [4, 24],
            "serveAllStyles": False,
        },
        "styles": {
            name: {"style": f"{name}.json", "serve_rendered": True, "serve_data": False}
            for name in STYLES
        },
        "data": {SOURCE: {"mbtiles": MBTILES}},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("app_style_dir", type=pathlib.Path)
    parser.add_argument("render_dir", type=pathlib.Path)
    parser.add_argument("--quality", type=int, default=80)
    args = parser.parse_args()

    styles_dir = args.render_dir / "styles"
    styles_dir.mkdir(parents=True, exist_ok=True)
    for name, asset in STYLES.items():
        style = json.loads((args.app_style_dir / asset).read_text(encoding="utf-8"))
        out = rewrite(style, asset)
        (styles_dir / f"{name}.json").write_text(
            json.dumps(out, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n"
        )
    (args.render_dir / "config.json").write_text(
        json.dumps(config(args.quality), indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    print(f"styles {', '.join(STYLES)} and config.json written to {args.render_dir}")


if __name__ == "__main__":
    main()
