#!/usr/bin/env python3
"""Generate valid CDDA PWA icons using only the Python standard library."""
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def make_png(size, path):
    rows = []
    for y in range(size):
        row = bytearray([0])  # PNG filter: None
        for x in range(size):
            nx = (x - size / 2) / (size / 2)
            ny = (y - size / 2) / (size / 2)
            radius = math.hypot(nx, ny)
            color = (24, 34, 28, 255)
            if abs(nx) < 0.82 and abs(ny) < 0.82:
                color = (40, 61, 48, 255)
            angle = math.atan2(ny, nx)
            if 0.43 < radius < 0.72 and abs(math.sin(angle * 3)) < 0.17:
                color = (193, 205, 147, 255)
            if radius < 0.40:
                color = (193, 205, 147, 255)
            if radius < 0.18:
                color = (40, 61, 48, 255)
            row.extend(color)
        rows.append(bytes(row))

    def chunk(kind, data):
        body = kind + data
        return (struct.pack(">I", len(data)) + body
                + struct.pack(">I", zlib.crc32(body) & 0xffffffff))

    raw = b"".join(rows)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9))
           + chunk(b"IEND", b""))
    path.write_bytes(png)

make_png(512, ROOT / "icon.png")
make_png(192, ROOT / "icon-192.png")
print("Generated icon.png (512x512) and icon-192.png (192x192)")
