#!/bin/bash
# Packs a built .app into an .ipa for Sideloadly.
# The signature is ad hoc (not from Apple). It exists to carry the entitlements, which
# the sideloading tool reads to know that the app needs an App Group.
set -euo pipefail

app="$1"
ipa="$2"
extension="$app/PlugIns/CallDirectory.appex"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

[ -d "$extension" ] || { echo "error: $extension not found" >&2; exit 1; }

group="$(/usr/libexec/PlistBuddy -c 'Print :AppGroupIdentifier' "$app/Info.plist")"
case "$group" in
  group.*) ;;
  *) echo "error: unexpected App Group '$group'" >&2; exit 1 ;;
esac

cat > "$work/entitlements.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.application-groups</key><array><string>$group</string></array>
</dict></plist>
PLIST

# Inside out: the app signature seals the extension.
for bundle in "$extension" "$app"; do
  codesign --force --sign - --timestamp=none --entitlements "$work/entitlements.plist" "$bundle"
  codesign --verify --strict "$bundle"
  signed="$(codesign --display --entitlements - --xml "$bundle" 2>/dev/null)"
  [[ "$signed" == *"$group"* ]] || { echo "error: entitlements missing in $bundle" >&2; exit 1; }
done

mkdir -p "$work/Payload" "$(dirname "$ipa")"
cp -R "$app" "$work/Payload/"
output="$(cd "$(dirname "$ipa")" && pwd)/$(basename "$ipa")"
rm -f "$output"
(cd "$work" && zip -qry "$output" Payload)
echo "$output"
