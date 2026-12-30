#!/usr/bin/env python3
"""Regenerate the built-in sample 3D LUTs.

These are analytic demo looks, not measurements of real film stocks and not
copies of third-party LUTs. They are generated from the grade parameters below
on a 33x33x33 RGB grid.

Usage:
    python3 tools/generate_demo_luts.py
    python3 tools/generate_demo_luts.py --output /tmp/luts

This script only writes Resources/*.cube. It does not modify
Resources/looks.json, which is the hand-maintained look manifest.
"""

from __future__ import annotations

import argparse
from pathlib import Path

# id, display title, grade parameters
LOOKS = [
    (
        "bmber",
        "Bmber 400",
        dict(
            temp=0.16,
            tint=0.03,
            contrast=1.06,
            sat=0.93,
            lift=0.03,
            gamma=(1.02, 1.0, 0.96),
            shadow=(0.02, 0.01, -0.01),
            high=(0.06, 0.03, -0.02),
        ),
    ),
    (
        "werdant",
        "Werdant 200",
        dict(
            temp=-0.05,
            tint=0.02,
            contrast=1.02,
            sat=0.85,
            lift=0.02,
            gamma=(0.98, 1.02, 1.0),
            shadow=(-0.01, 0.03, 0.02),
            high=(0, 0.01, 0.03),
        ),
    ),
    (
        "mocturne",
        "Mocturne 800",
        dict(
            temp=-0.12,
            tint=-0.02,
            contrast=1.16,
            sat=0.82,
            lift=0,
            gamma=(0.96, 1.0, 1.05),
            shadow=(-0.01, 0, 0.04),
            high=(0.02, 0.02, 0.05),
        ),
    ),
    (
        "sierra",
        "Sierra 100",
        dict(
            temp=0,
            tint=0,
            contrast=1.10,
            sat=1.0,
            lift=0.01,
            gamma=(1.0, 1.0, 1.0),
            shadow=(0, 0, 0),
            high=(0, 0, 0),
        ),
    ),
    (
        "mono",
        "Monochrome 400",
        dict(
            temp=0,
            tint=0,
            contrast=1.08,
            sat=0,
            lift=0.02,
            gamma=(1.0, 1.0, 1.0),
            shadow=(0, 0, 0),
            high=(0, 0, 0),
        ),
    ),
    (
        "sunbleach",
        "Sunbleach 200",
        dict(
            temp=0.12,
            tint=0.04,
            contrast=0.92,
            sat=0.78,
            lift=0.07,
            gamma=(1.04, 1.0, 0.94),
            shadow=(0.03, 0.02, 0),
            high=(0.05, 0.03, 0),
        ),
    ),
]

SIZE = 33


def clamp(value: float) -> float:
    return max(0.0, min(1.0, value))


def grade(r: float, g: float, b: float, p: dict) -> tuple[float, float, float]:
    # Temperature / tint.
    r *= 1 + p["temp"] * 0.18
    b *= 1 - p["temp"] * 0.18
    g *= 1 + p["tint"] * 0.08

    # Contrast around mid-grey.
    r = (r - 0.5) * p["contrast"] + 0.5
    g = (g - 0.5) * p["contrast"] + 0.5
    b = (b - 0.5) * p["contrast"] + 0.5

    # Lift / black point.
    lift = p["lift"]
    r = lift + r * (1 - lift)
    g = lift + g * (1 - lift)
    b = lift + b * (1 - lift)

    # Split toning.
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    shadow_weight = max(0.0, 1 - luma * 2)
    highlight_weight = max(0.0, (luma - 0.5) * 2)
    r += p["shadow"][0] * shadow_weight * 0.09 + p["high"][0] * highlight_weight * 0.09
    g += p["shadow"][1] * shadow_weight * 0.09 + p["high"][1] * highlight_weight * 0.09
    b += p["shadow"][2] * shadow_weight * 0.09 + p["high"][2] * highlight_weight * 0.09

    # Per-channel gamma.
    r = clamp(r) ** p["gamma"][0]
    g = clamp(g) ** p["gamma"][1]
    b = clamp(b) ** p["gamma"][2]

    # Saturation around luma.
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    r = luma + (r - luma) * p["sat"]
    g = luma + (g - luma) * p["sat"]
    b = luma + (b - luma) * p["sat"]

    return clamp(r), clamp(g), clamp(b)


def write_cube(path: Path, title: str, params: dict) -> None:
    lines = [
        f'TITLE "{title}"',
        f"LUT_3D_SIZE {SIZE}",
        "DOMAIN_MIN 0.0 0.0 0.0",
        "DOMAIN_MAX 1.0 1.0 1.0",
        "",
    ]
    for blue in range(SIZE):
        for green in range(SIZE):
            for red in range(SIZE):
                r, g, b = grade(
                    red / (SIZE - 1),
                    green / (SIZE - 1),
                    blue / (SIZE - 1),
                    params,
                )
                lines.append(f"{r:.5f} {g:.5f} {b:.5f}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output",
        type=Path,
        default=repo_root / "Resources",
        help="Output directory for .cube files (default: Resources)",
    )
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    for look_id, title, params in LOOKS:
        path = args.output / f"{look_id}.cube"
        write_cube(path, title, params)
        print(f"wrote {path}")

    print(f"generated {len(LOOKS)} sample LUTs")


if __name__ == "__main__":
    main()
