#!/bin/bash
# Proves that the generated data in src/shared is up to date and gives the same answers as
# computing everything afresh. Run from anywhere:  LUAU=path/to/luau tests/RegionData.test.sh
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
LUAU="${LUAU:-luau}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

passed=0
failed=0
LUAU="$LUAU" "$repo/tools/region/build.sh" "$tmp/out" "$tmp/exact" >/dev/null

for name in RegionData RoadData GroundData LotsData CityData; do
	if cmp -s "$tmp/out/$name.luau" "$repo/src/shared/$name.luau"; then
		passed=$((passed + 1))
	else
		failed=$((failed + 1))
		echo "FAIL: src/shared/$name.luau is out of date: run tools/region/build.sh"
	fi
done

# exact/ works everything out with full numbers, stored/ reads the files of the game
mkdir -p "$tmp/stored"
cp "$repo"/src/shared/*.luau "$tmp/stored/"
cp "$repo/tools/region/compare.luau" "$tmp/"
if (cd "$tmp" && "$LUAU" -O2 compare.luau); then
	passed=$((passed + 1))
else
	failed=$((failed + 1))
fi

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
