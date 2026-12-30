#!/usr/bin/env bash
# Regenerate the built-in sample textures with ffmpeg.
#
# Usage:
#   ./tools/generate_demo_textures.sh
#   ./tools/generate_demo_textures.sh /tmp/textures
#
# Outputs:
#   overlay_warm.png  (1200x800, warm light leak)
#   overlay_cool.png  (1200x800, cool light leak)
#   noise.png         (1024x1024, 8-bit grayscale grain)
#
# The noise texture is random by design; running this script again produces a
# different grain pattern. The overlays are deterministic.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/Resources}"

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "ffmpeg is required" >&2
  exit 1
fi

mkdir -p "$OUT"

# Warm leak: Gaussian blob centered near the top-right.
ffmpeg -y -v error \
  -f lavfi -i color=c=black:s=1200x800 \
  -vf "geq=\
r='255*exp(-((X-1000)*(X-1000)+(Y-150)*(Y-150))/(2*260*260))':\
g='150*exp(-((X-1000)*(X-1000)+(Y-150)*(Y-150))/(2*260*260))':\
b='70*exp(-((X-1000)*(X-1000)+(Y-150)*(Y-150))/(2*260*260))'" \
  -frames:v 1 "$OUT/overlay_warm.png"

# Cool leak: Gaussian blob centered near the top-left.
ffmpeg -y -v error \
  -f lavfi -i color=c=black:s=1200x800 \
  -vf "geq=\
r='90*exp(-((X-180)*(X-180)+(Y-160)*(Y-160))/(2*240*240))':\
g='170*exp(-((X-180)*(X-180)+(Y-160)*(Y-160))/(2*240*240))':\
b='255*exp(-((X-180)*(X-180)+(Y-160)*(Y-160))/(2*240*240))'" \
  -frames:v 1 "$OUT/overlay_cool.png"

# Static grayscale grain. alls=90 controls strength; allf=t makes it random.
ffmpeg -y -v error \
  -f lavfi -i "color=c=gray:s=1024x1024,format=gray" \
  -vf "noise=alls=90:allf=t" \
  -frames:v 1 -pix_fmt gray "$OUT/noise.png"

echo "wrote $OUT/overlay_warm.png"
echo "wrote $OUT/overlay_cool.png"
echo "wrote $OUT/noise.png"
