#!/bin/bash
# Makes the generated modules of the map from the numbers in this folder.
#   tools/region/build.sh            writes src/shared/{Region,Road,Ground,Lots,City}Data.luau
#   tools/region/build.sh OUT [WORK] writes them into OUT (and keeps the working folder in WORK)
# Needs the luau command line tool (LUAU=path/to/luau if it is not on PATH).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
shared="$here/../../src/shared"
out="${1:-$shared}"
LUAU="${LUAU:-luau}"
command -v "$LUAU" >/dev/null || { echo "luau not found: set LUAU=path/to/luau" >&2; exit 1; }

# A working folder where the game's own modules read data that is being computed right now.
if [ -n "${2:-}" ]; then
	work="$2"
	mkdir -p "$work"
else
	work="$(mktemp -d)"
	trap 'rm -rf "$work"' EXIT
fi
for name in Region Countryside RegionGround RegionLots CityPlan PlanShapes Unpack; do
	cp "$shared/$name.luau" "$work/"
done
cp "$here/Pack.luau" "$here/MapGreens.luau" "$here/write.luau" "$work/"
cp "$here/MapRoads.luau" "$work/RegionData.luau"
echo 'return require("./RegionData").roads' >"$work/RoadData.luau"
cp "$here/MapGround.luau" "$work/GroundData.luau"
cp "$here/MapLots.luau" "$work/LotsData.luau"
cp "$here/MapCity.luau" "$work/CityData.luau"

(cd "$work" && "$LUAU" -O2 write.luau) >"$work/all.txt"

# cut into files beside the target, then move each into place in one step
mkdir -p "$out"
parts="$(mktemp -d "$out/.build.XXXXXX")"
awk -v dir="$parts" '/^=== /{ file = dir "/" $2 ".luau"; next } { print > file }' "$work/all.txt"
for name in RegionData RoadData GroundData LotsData CityData; do
	[ -s "$parts/$name.luau" ] || { echo "build failed: no $name" >&2; rm -rf "$parts"; exit 1; }
done
mv "$parts"/*.luau "$out/"
rmdir "$parts"
wc -c "$out"/{RegionData,RoadData,GroundData,LotsData,CityData}.luau
