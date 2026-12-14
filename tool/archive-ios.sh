#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# The SDK used to link the binary is independent of the minimum iOS version.
sdk=$(xcrun --sdk iphoneos --show-sdk-version)
if [[ ! $sdk =~ ^[1-9][0-9]*(\.[0-9]+)*$ ]] || (( ${sdk%%.*} < 27 )); then
  echo "An iOS 27 or newer SDK is required. Select Xcode 27 or newer with DEVELOPER_DIR." >&2
  exit 1
fi

flutter pub get --enforce-lockfile
flutter build ipa --release --no-pub --target lib/main.dart "$@"

# Verify the archive too. Flutter and the invoking shell can select different tools.
info=build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app/Info.plist
linked=$(plutil -extract DTSDKName raw -o - "$info")
if [[ $linked != "iphoneos$sdk" ]]; then
  echo "The archive used $linked. Expected iphoneos$sdk. Check the Xcode selection." >&2
  exit 1
fi
echo "Verified archive SDK $linked"
