#!/bin/bash
set -eu

cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH:$HOME/flutter/bin:$HOME/development/flutter/bin"

fail() {
  printf '\n%s\n' "$1" >&2
  if [ -t 0 ]; then
    read -r -p "Press Return to close. " _ || true
  fi
  exit 1
}

[ "$(uname -s)" = Darwin ] || fail "Run this file on a Mac with Xcode."
command -v flutter >/dev/null || fail "Flutter was not found. Install Flutter 3.38.9 (or a compatible newer version) and add its bin folder to PATH."
command -v pod >/dev/null || fail "CocoaPods was not found. Install it on this Mac, then run this file again."
xcodebuild -version >/dev/null || fail "Open Xcode and finish the first-run setup."
xcrun --sdk iphoneos --show-sdk-path >/dev/null || fail "Install the iOS platform in Xcode Settings > Components."

mode="${1:-}"
if [ -z "$mode" ]; then
  printf '\nUM Nav for iOS\n\n1  Build and install on a connected iPhone\n2  Export a development IPA\n3  Prepare the Xcode workspace for first-time signing\n\n'
  read -r -p "Choose [1/2/3, default 1]: " mode || exit 0
  mode="${mode:-1}"
fi

case "$mode" in
  1|install|2|ipa|3|setup) ;;
  *) fail "Choose 1, 2, or 3." ;;
esac

flutter pub get || fail "Could not fetch Flutter dependencies. Check the output above."

case "$mode" in
  1|install)
    flutter run --release --no-resident || fail "Installation failed. Check iPhone trust, Developer Mode, and Runner signing in Xcode."
    printf '\nUM Nav was installed on the selected device.\n'
    ;;
  2|ipa)
    flutter build ipa --release --export-method development || fail "IPA build failed. Check the output above and Runner signing in Xcode."
    ipa=(build/ios/ipa/*.ipa)
    [ -f "${ipa[0]}" ] || fail "Xcode produced an archive, but no IPA. Review the signing and export error above."
    /usr/bin/open build/ios/ipa
    ;;
  3|setup)
    flutter build ios --release --no-codesign --config-only || fail "Could not prepare the workspace. Check the output above."
    /usr/bin/open ios/Runner.xcworkspace
    printf '\nIn Xcode, select Runner > Signing & Capabilities and choose your Team.\n'
    ;;
esac
