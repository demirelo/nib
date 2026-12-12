#!/bin/bash
# Makes the installer: a disk image with Nib.app and a shortcut to the Applications folder.
#   bash Source/make-dmg.sh [build folder]     default build folder: Source/Build
# The result is <build folder>/Nib-<version>.dmg. The user opens it and drags Nib to Applications.
# Signing: NIB_SIGN if it is set, else a "Developer ID Application" identity of this Mac, else ad hoc.
# An "Apple Development" identity is never picked here: the name of that certificate holds the
# developer's email address, and everybody who downloads the image can read it.
# Set NIB_NOTARY_PROFILE to an existing notarytool Keychain profile to request notarization.
# Only that explicit setting submits a Developer ID signed image to Apple.
set -euo pipefail

source_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
build_dir="${1:-"$source_dir/Build"}"
mkdir -p "$build_dir"

# Moves a file or folder to the Trash instead of deleting it. Returns an error when the Trash refuses.
trash() {
  if [[ -e "$1" ]]; then mv -- "$1" "$HOME/.Trash/$(basename "$1")-$(date +%Y%m%d-%H%M%S)-$$"; fi
}

# All notes go to stderr: the last line of stdout is the path of the image.
if [[ -n "${NIB_SIGN:-}" ]]; then
  echo "Signing with NIB_SIGN: $NIB_SIGN" >&2
else
  found="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application[^"]*\)".*/\1/p' | head -1)"
  if [[ -n "$found" ]]; then
    export NIB_SIGN="$found"
    echo "Signing with: $NIB_SIGN" >&2
  else
    export NIB_SIGN="-"
    echo "Signing: ad hoc, because this Mac has no \"Developer ID Application\" identity and NIB_SIGN is not set." >&2
  fi
fi
layout=standard
if [[ -n "${NIB_NOTARY_PROFILE:-}" ]]; then
  if [[ "$NIB_SIGN" != "Developer ID Application:"* ]]; then
    echo "Notarization requires a Developer ID Application signing identity." >&2
    exit 1
  fi
  layout=notarized
elif [[ "$NIB_SIGN" == "-" ]]; then
  echo "An ad hoc build asks its user for the Accessibility permission again after each update." >&2
fi

app="$(bash "$source_dir/build.sh" "$build_dir" | tail -1)"
bash "$source_dir/test.sh"
version="$(/usr/bin/defaults read "$app/Contents/Info" CFBundleShortVersionString)"
image="$build_dir/Nib-$version.dmg"
stage="$build_dir/dmg"
# Finder writes the path of the draft image into the image itself (in .DS_Store, for the background
# picture). A draft in the build folder would put the builder's user name and folder names into every
# copy of the installer. So the draft lives in a neutral temporary folder.
work="$(/usr/bin/mktemp -d /private/tmp/nib-image.XXXXXX)"
draft="$work/draft.dmg"
candidate="$work/Nib-$version.dmg"

# ditto merges into a folder that exists, so files of an older build would stay in the image.
trash "$stage"
mkdir -p "$stage/.background"
/usr/bin/ditto "$app" "$stage/Nib.app"
ln -sfn /Applications "$stage/Applications"
xcrun swift "$source_dir/Installer.swift" "$stage" "$layout"

/usr/bin/hdiutil create -quiet -ov -volname Nib -srcfolder "$stage" -fs HFS+ -format UDRW "$draft"
# The draft is mounted in the work folder, not in /Volumes. The user may have a Nib installer open,
# and a second volume with that name must not disturb it. Finder gets the folder path, not the name.
volume="$work/mount"
mkdir "$volume"
/usr/bin/hdiutil attach "$draft" -quiet -noautoopen -mountpoint "$volume"

# Finder adds a 28 point title bar to the 600 × 444 or 600 × 284 point background.
if ! /usr/bin/osascript - "$volume" "$layout" >/dev/null <<'SCRIPT'
on run arguments
  set imagePath to (POSIX file (item 1 of arguments)) as alias
  set showHelp to (item 2 of arguments is "standard")
  set bottomEdge to 432
  if showHelp then set bottomEdge to 592
  with timeout of 30 seconds
    tell application "Finder"
      -- Not "target": that word is a property of a Finder window.
      set place to item imagePath
      open place
      set shown to container window of place
      set current view of shown to icon view
      set toolbar visible of shown to false
      set statusbar visible of shown to false
      set bounds of shown to {200, 120, 800, bottomEdge}
      set options to icon view options of shown
      set arrangement of options to not arranged
      set icon size of options to 96
      set text size of options to 13
      set background picture of options to file ".background:background.png" of place
      set position of item "Nib.app" of place to {164, 169}
      set position of item "Applications" of place to {436, 169}
      if showHelp then
        set position of item "Privacy & Security.inetloc" of place to {486, 343}
        set extension hidden of item "Privacy & Security.inetloc" of place to true
      end if
      update place without registering applications
      delay 1
      close shown
    end tell
  end timeout
end run
SCRIPT
then
  /usr/bin/hdiutil detach "$volume" -quiet || true
  echo "Finder did not set the window layout, so the image would show no install steps." >&2
  echo "Allow this terminal to control Finder (System Settings, Privacy & Security, Automation), then run the script again." >&2
  exit 1
fi

/bin/sync
# This is the volume that this script attached a moment ago, not one of the user.
/usr/bin/hdiutil detach "$volume" -quiet
# Keep the last good installer until all checks on the new image pass.
/usr/bin/hdiutil convert "$draft" -quiet -format UDZO -imagekey zlib-level=9 -o "$candidate"
trash "$draft" || echo "Note: could not move the draft image to the Trash. It stays at $draft." >&2
/usr/bin/hdiutil verify -quiet "$candidate"

# Last check: the finished image must not hold the home folder or the user name of this Mac.
check="$work/check"
/usr/bin/hdiutil attach "$candidate" -quiet -noautoopen -readonly -nobrowse -mountpoint "$check"
trap '/usr/bin/hdiutil detach "$check" -quiet' EXIT
test -s "$check/.DS_Store"
cmp "$stage/.background/background.png" "$check/.background/background.png"
if [[ "$layout" == standard ]]; then
  link="Privacy & Security.inetloc"
  cmp "$stage/$link" "$check/$link"
  test "$(GetFileInfo -aC "$check/$link")" = 1
  cmp "$stage/$link/..namedfork/rsrc" "$check/$link/..namedfork/rsrc"
else
  test ! -e "$check/Privacy & Security.inetloc"
fi
leaks="$(/usr/bin/grep -r -l -a -F -e "$HOME" -e "Users/$USER" -e "Users:$USER" "$check" 2>/dev/null || true)"
/usr/bin/hdiutil detach "$check" -quiet
trap - EXIT
if [[ -n "$leaks" ]]; then
  echo "The image holds the home folder or user name of this Mac. It is not safe to publish:" >&2
  echo "$leaks" >&2
  trash "$candidate" || true
  exit 1
fi
if [[ "$layout" == notarized ]]; then
  /usr/bin/codesign --timestamp --sign "$NIB_SIGN" "$candidate"
  /usr/bin/codesign --verify --strict "$candidate"
  xcrun notarytool submit "$candidate" --keychain-profile "$NIB_NOTARY_PROFILE" \
    --wait --no-progress --output-format plist >"$work/result.plist"
  if [[ "$(/usr/libexec/PlistBuddy -c 'Print :status' "$work/result.plist")" != Accepted ]]; then
    echo "Apple did not accept this build. See $work/result.plist." >&2
    exit 1
  fi
  xcrun stapler staple "$candidate"
  xcrun stapler validate "$candidate"
  /usr/sbin/spctl --assess --type open --context context:primary-signature "$candidate"
fi
trash "$image"
mv -- "$candidate" "$image"
echo "$image"
