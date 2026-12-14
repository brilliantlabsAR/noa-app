#!/usr/bin/env python3
"""Builds assets/map/noa_countries.bin: which country each 0.05° square (about
5 km) of the world belongs to, for the Global crowd (MapCountryGrid in the app).

Source: Natural Earth 1:50m Admin 0 – Countries (public domain),
https://github.com/nvkelso/natural-earth-vector/blob/master/geojson/ne_50m_admin_0_countries.geojson

Usage (download the file first, into a folder of its own):
    python3 -I scripts/map/build_country_grid.py <ne_50m_admin_0_countries.geojson> assets/map/noa_countries.bin

A square belongs to a country when its centre is inside one of the
country's polygons, or a coastline point of the country falls in it (small
islands such as Singapore). Squares are small enough that coasts need no
widening: at city zoom a face on a coastal square is at most ~5 km out to
sea (a wider 0.25° grid with a square of sea round every coast put faces
well out on the water there).

File format (little-endian):
    b"NOAC", u8 version (1), u16 cols, u16 rows, u16 cell size in 1/1000°,
    u8 country count, then runs over the grid row by row from 90°N and
    180°W: u8 country index (0 = sea), u16 run length.
"""

import json
import struct
import sys

CELL = 0.05
COLS = round(360 / CELL)
ROWS = round(180 / CELL)


def rasterize(features):
    grid = bytearray(COLS * ROWS)
    for index, feature in enumerate(features, start=1):
        geometry = feature.get("geometry") or {}
        kind = geometry.get("type")
        coords = geometry.get("coordinates") or []
        polygons = [coords] if kind == "Polygon" else coords if kind == "MultiPolygon" else []
        for polygon in polygons:
            crossings = {}
            for ring in polygon:
                n = len(ring)
                for k in range(n):
                    ax, ay = ring[k][0], ring[k][1]
                    bx, by = ring[(k + 1) % n][0], ring[(k + 1) % n][1]
                    row = min(ROWS - 1, max(0, int((90 - ay) // CELL)))
                    col = min(COLS - 1, max(0, int((ax + 180) // CELL)))
                    if grid[row * COLS + col] == 0:
                        grid[row * COLS + col] = index
                    if ay == by:
                        continue
                    lo, hi = min(ay, by), max(ay, by)
                    first = max(0, int(-(-((90 - hi) / CELL - 0.5) // 1)))
                    last = min(ROWS - 1, int(((90 - lo) / CELL - 0.5) // 1))
                    for r in range(first, last + 1):
                        lat = 90 - (r + 0.5) * CELL
                        if lat < lo or lat >= hi:
                            continue
                        x = ax + (lat - ay) / (by - ay) * (bx - ax)
                        crossings.setdefault(r, []).append(x)
            for r, xs in crossings.items():
                xs.sort()
                for k in range(0, len(xs) - 1, 2):
                    c0 = max(0, int(-(-((xs[k] + 180) / CELL - 0.5) // 1)))
                    c1 = min(COLS - 1, int(((xs[k + 1] + 180) / CELL - 0.5) // 1))
                    for c in range(c0, c1 + 1):
                        grid[r * COLS + c] = index
    return grid



def encode(grid, count):
    body = bytearray()
    i = 0
    total = len(grid)
    while i < total:
        value = grid[i]
        run = 1
        while i + run < total and grid[i + run] == value and run < 0xFFFF:
            run += 1
        body += struct.pack("<BH", value, run)
        i += run
    header = b"NOAC" + struct.pack("<BHHHB", 1, COLS, ROWS, int(CELL * 1000), count)
    return header + body


def main():
    source, target = sys.argv[1], sys.argv[2]
    with open(source, encoding="utf-8") as f:
        features = json.load(f)["features"]
    if len(features) > 255:
        raise SystemExit("more than 255 countries")
    grid = rasterize(features)
    data = encode(grid, len(features))
    with open(target, "wb") as f:
        f.write(data)
    print(f"{target}: {len(features)} countries, {len(data)} bytes")


if __name__ == "__main__":
    main()
