#!/usr/bin/env bash
# Puts Geofabrik's newest extract of each area in areas.txt on one release, named after today.
# Needs gh with GH_TOKEN and GH_REPO.
set -euo pipefail

KEPT=4
ask() { curl --fail --silent --show-error --location --proto '=https' --retry 3 --retry-delay 60 --retry-connrefused \
  --user-agent 'osm-weekly/1.0' "$@"; }

mapfile -t areas < areas.txt
today=$(date -u +%F)
# A run cut off in the middle leaves a draft, which is no release: it is made anew.
case $(gh release view "$today" --json isDraft --jq .isDraft 2>/dev/null || true) in
  false) echo "$today is here already"; exit 0 ;;
  true) gh release delete "$today" --yes ;;
esac

cd "$(mktemp -d)"
notes="Unchanged from Geofabrik. © OpenStreetMap contributors, ODbL 1.0."
for area in "${areas[@]}"; do
  name=${area##*/}.osm.pbf
  # The latest's address sends on to a dated file; that one is fetched, and checked against its own MD5.
  dated=$(ask --head --output /dev/null --write-out '%{url_effective}' \
    "https://download.geofabrik.de/$area-latest.osm.pbf")
  [[ $dated =~ ^https://download\.geofabrik\.de/.*-[0-9]{6}\.osm\.pbf$ ]] ||
    { echo "not a dated file: $dated"; exit 1; }
  ask --output "$name" "$dated"
  sum=$(ask "$dated.md5" | cut -d' ' -f1)
  echo "$sum  $name" | tee "$name.md5" | md5sum --check
  notes+=$'\n'"- $name: $dated"
done

# The release is shown only once all files are up.
gh release create "$today" ./*.osm.pbf ./*.md5 --latest --title "$today" --notes "$notes"

gh release list --limit 100 --json tagName --jq '.[].tagName' | { grep -E '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' || true; } |
  sort -r | tail -n +$((KEPT + 1)) |
  while read -r old; do gh release delete "$old" --yes --cleanup-tag; done
