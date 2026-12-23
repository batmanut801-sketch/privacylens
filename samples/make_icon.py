#!/usr/bin/env python3
"""Generates the PrivacyLens app icon (1024x1024 PNG, no alpha) with no third-party libraries."""
import math
import struct
import sys
import zlib

SIZE = 1024


def smoothstep(edge0, edge1, x):
    if edge0 == edge1:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def dist_segment(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    length2 = vx * vx + vy * vy
    t = 0.0 if length2 == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / length2))
    cx, cy = ax + t * vx, ay + t * vy
    return math.hypot(px - cx, py - cy)


def sd_box(px, py, cx, cy, half_w, half_h, radius):
    dx = abs(px - cx) - (half_w - radius)
    dy = abs(py - cy) - (half_h - radius)
    outside = math.hypot(max(dx, 0.0), max(dy, 0.0))
    inside = min(max(dx, dy), 0.0)
    return outside + inside - radius


def icon_pixel(x, y):
    # Flat deep indigo background with a lighter indigo disc behind the lens.
    r, g, b = (0.216, 0.184, 0.651)
    disc = 1.0 - smoothstep(-1.2, 1.2, math.hypot(x - 480.0, y - 474.0) - 318.0)
    r = mix(r, 0.298, disc)
    g = mix(g, 0.259, disc)
    b = mix(b, 0.769, disc)

    white = (0.98, 0.98, 1.0)
    coverage = 0.0

    # Magnifying lens ring.
    lens_d = abs(math.hypot(x - 468.0, y - 462.0) - 186.0) - 34.0
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, lens_d))

    # Lens handle.
    handle_d = dist_segment(x, y, 606.0, 604.0, 762.0, 760.0) - 36.0
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, handle_d))

    # Lock body inside the lens.
    body_d = sd_box(x, y, 468.0, 512.0, 80.0, 64.0, 22.0)
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, body_d))

    # Lock shackle (arc of a ring).
    ring = math.hypot(x - 468.0, y - 430.0)
    shackle_d = abs(ring - 50.0) - 15.0
    if y > 432.0:
        shackle_d = 1000.0
    coverage = max(coverage, 1.0 - smoothstep(-1.2, 1.2, shackle_d))

    # Keyhole cut into the lock body (background tinted).
    keyhole = min(
        math.hypot(x - 468.0, y - 500.0) - 15.0,
        dist_segment(x, y, 468.0, 506.0, 468.0, 540.0) - 8.0,
    )
    keyhole_cov = 1.0 - smoothstep(-1.2, 1.2, keyhole)

    r = mix(r, white[0], coverage)
    g = mix(g, white[1], coverage)
    b = mix(b, white[2], coverage)

    cut = (0.20, 0.22, 0.62)
    r = mix(r, cut[0], keyhole_cov * coverage)
    g = mix(g, cut[1], keyhole_cov * coverage)
    b = mix(b, cut[2], keyhole_cov * coverage)

    # Rounded corners (icon mask is applied by iOS, keep full bleed).
    return (
        int(max(0.0, min(1.0, r)) * 255),
        int(max(0.0, min(1.0, g)) * 255),
        int(max(0.0, min(1.0, b)) * 255),
    )


def write_png(path, rows):
    raw = b"".join(b"\x00" + bytes(row) for row in rows)

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(png)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "AppIcon.png"
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            row.extend(icon_pixel(x + 0.5, y + 0.5))
        rows.append(row)
    write_png(out, rows)
    print("wrote", out)


if __name__ == "__main__":
    main()
