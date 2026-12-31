#!/usr/bin/env bash
#
# Dessine la Bible imprimée en 3D sur le Mac, hors écran et sans simulateur,
# avec les sources mêmes de l'app.
#
#   scripts/render-printed-bible.sh <dossier>

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
sources="$root/app/Packages/ONTFeatures/Sources/PrintedBibleFeature"

if [ $# -ne 1 ]; then
  sed -n '3,6p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
case "$1" in /*) out="$1" ;; *) out="$PWD/$1" ;; esac

work="$(mktemp -d "${TMPDIR:-/tmp}/printed-bible.XXXXXX")"
trap 'rm -rf "$work"' EXIT

nice -n 10 xcrun swiftc -O -swift-version 6 -target arm64-apple-macos15.0 \
  "$sources"/{BookShape,BookMesh,MountainMark,CoverArtwork,BookShader,BookSkin,BookMotion,BookLight,BookStudio}.swift \
  "$root/scripts/printed-bible/main.swift" -o "$work/render"

"$work/render" "$root/app/Resources/Fonts" "$out"
