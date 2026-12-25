#!/usr/bin/env bash
# L'épreuve de `remove-stale-swift-modules.sh`, sur des produits fabriqués.
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/remove-stale-swift-modules.sh"
products="$(mktemp -d)"
trap 'rm -rf "$products"' EXIT

fail() { echo "✗ $1" >&2; exit 1; }

"$script" "$products" >/dev/null || fail "un premier run, sans produits, doit passer"

mkdir -p "$products/ReadingFeature.swiftmodule" "$products/ONTData.swiftmodule" \
  "$products/ONT.swiftmodule" \
  "$products/PackageFrameworks/ReadingFeature.framework/Modules/ReadingFeature.swiftmodule" \
  "$products/PackageFrameworks/ONTData_374467DB025E9E72_PackageProduct.framework"
"$script" "$products" >/dev/null

[ ! -e "$products/ReadingFeature.swiftmodule" ] || fail "l'interface périmée est restée"
[ -d "$products/PackageFrameworks/ReadingFeature.framework/Modules/ReadingFeature.swiftmodule" ] \
  || fail "l'interface du framework a disparu"
[ -d "$products/ONTData.swiftmodule" ] || fail "un paquet que ONT tient à jour a été retiré"
[ -d "$products/ONT.swiftmodule" ] || fail "l'interface de l'app a été retirée"
echo "✓ seule l'interface périmée est retirée"
