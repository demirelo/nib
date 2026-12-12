#!/bin/bash
# Test both Finder layouts without a signing identity, network access or an open Finder window.
set -euo pipefail
source_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
base="$(mktemp -d "${TMPDIR:-/tmp}/nib-layout.XXXXXXXX")"
trap 'rm -rf "$base"' EXIT
# A requested notarization must stop before the build if only ad hoc signing is available.
if NIB_SIGN=- NIB_NOTARY_PROFILE=test-only bash "$source_dir/make-dmg.sh" "$base/unsigned" >"$base/result" 2>&1; then
  exit 1
fi
grep -q 'Notarization requires a Developer ID Application' "$base/result"
test ! -e "$base/unsigned/Nib.app"
for layout in standard notarized; do
  folder="$base/$layout"
  mkdir -p "$folder/.background"
  xcrun swift "$source_dir/Installer.swift" "$folder" "$layout"
  link="$folder/Privacy & Security.inetloc"
  if [[ "$layout" == standard ]]; then
    test "$(/usr/libexec/PlistBuddy -c 'Print :URL' "$link")" = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Security"
    test "$(GetFileInfo -aC "$link")" = 1
    test -s "$link/..namedfork/rsrc"
    height=888
  else
    test ! -e "$link"
    height=568
  fi
  png="$folder/.background/background.png"
  test "$(sips -g pixelWidth "$png" | awk '/pixelWidth/ {print $2}')" = 1200
  test "$(sips -g pixelHeight "$png" | awk '/pixelHeight/ {print $2}')" = "$height"
done
echo "Both installer layouts and the System Settings shortcut passed."
