#!/bin/bash

set -euo pipefail

allow_adhoc=false
if [[ "${1:-}" == "--allow-adhoc" ]]; then
  allow_adhoc=true
  shift
fi

app_path="${1:-build/macos/Build/Products/Release/Kaiwe.app}"

if [[ ! -d "$app_path" ]]; then
  echo "Kaiwe macOS app not found: $app_path" >&2
  exit 1
fi

codesign --verify --deep --strict "$app_path"

signature_details="$(codesign -dv --verbose=4 "$app_path" 2>&1)"
if grep -q 'Signature=adhoc' <<<"$signature_details"; then
  if [[ "$allow_adhoc" != true ]]; then
    echo 'Kaiwe Release is ad-hoc signed. Supply a Developer ID Application build.' >&2
    exit 1
  fi
elif ! grep -q '^Authority=Developer ID Application:' <<<"$signature_details" ||
  grep -q '^TeamIdentifier=not set$' <<<"$signature_details"; then
  echo 'Kaiwe Release must use a Developer ID Application certificate with a Team ID.' >&2
  exit 1
fi
if ! grep -q 'flags=.*runtime' <<<"$signature_details"; then
  echo 'Kaiwe Release signature is missing Hardened Runtime.' >&2
  exit 1
fi

entitlements="$(codesign -d --entitlements - "$app_path" 2>&1)"
if grep -q 'com.apple.security.get-task-allow' <<<"$entitlements"; then
  echo 'Kaiwe Release must not include get-task-allow.' >&2
  exit 1
fi

if [[ "$allow_adhoc" == true ]]; then
  echo 'Kaiwe macOS ad-hoc test-build signature shape is valid.'
else
  echo 'Kaiwe macOS Developer ID Release signature shape is valid.'
fi
