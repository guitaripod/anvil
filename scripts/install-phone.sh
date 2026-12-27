#!/bin/bash
set -euo pipefail

usage="Builds a release of Anvil on a Mac, signs it and installs it on a phone over USB or Wi-Fi.
Set DEVICE_UDID, BUNDLE_ID, PROFILE (.mobileprovision), SIGN_IDENTITY (certificate SHA-1),
SIGN_P12 and SIGN_P12_PASSWORD_FILE. Installing over an existing copy keeps its data."

for name in DEVICE_UDID BUNDLE_ID PROFILE SIGN_IDENTITY SIGN_P12 SIGN_P12_PASSWORD_FILE; do
    [[ -n "${!name:-}" ]] || { printf '%s\n' "$usage" >&2; exit 2; }
done

cd "$(dirname "$0")/.."
work=$(mktemp -d)
keychain="$work/signing.keychain-db"
trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$work"' EXIT

xtool dev build -c release
app=xtool/Anvil.app
sdk=$(xcrun --sdk iphoneos --show-sdk-version)

/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$app/Info.plist"
vtool -set-build-version ios 17.0 "$sdk" -replace -output "$app/Anvil" "$app/Anvil"
cp "$PROFILE" "$app/embedded.mobileprovision"
security cms -D -i "$PROFILE" > "$work/profile.plist"
/usr/libexec/PlistBuddy -x -c "Print :Entitlements" "$work/profile.plist" > "$work/entitlements.plist"
/usr/libexec/PlistBuddy \
    -c "Delete :keychain-access-groups" \
    -c "Add :keychain-access-groups array" \
    -c "Add :keychain-access-groups:0 string $(/usr/libexec/PlistBuddy -c "Print :application-identifier" "$work/entitlements.plist")" \
    "$work/entitlements.plist"

secret=$(uuidgen)
security create-keychain -p "$secret" "$keychain"
security unlock-keychain -p "$secret" "$keychain"
security import "$SIGN_P12" -k "$keychain" -P "$(<"$SIGN_P12_PASSWORD_FILE")" -T /usr/bin/codesign >/dev/null
security find-certificate -a -c "Apple Worldwide Developer Relations" -p > "$work/wwdr.pem"
security import "$work/wwdr.pem" -k "$keychain" >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$secret" "$keychain" >/dev/null

codesign --force --keychain "$keychain" --sign "$SIGN_IDENTITY" --entitlements "$work/entitlements.plist" "$app"
codesign --verify --strict "$app"

ideviceinstaller -n -u "$DEVICE_UDID" install "$app"
ideviceinstaller -n -u "$DEVICE_UDID" list | grep -F "$BUNDLE_ID"
