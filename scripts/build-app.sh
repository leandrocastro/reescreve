#!/bin/bash
# Builds build/Reescreve.app from the Swift package and prints its path.
# With --install, moves it to /Applications and reopens it from there.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

app=build/Reescreve.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/Reescreve "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"

# macOS ties the Accessibility grant and the Keychain item to the signature.
# A signing identity keeps both across rebuilds; an ad-hoc signature ("-")
# changes on every build, and both have to be given again.
identity="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/^ *1\)/ { print $2 }')}"
codesign --force --sign "${identity:--}" "$app"

if [[ "${1:-}" == "--install" ]]; then
  installed=/Applications/Reescreve.app
  # `open` only brings a running app forward, so the old one has to be gone first.
  pkill -x Reescreve || true
  while pgrep -x Reescreve >/dev/null; do sleep 0.1; done
  rm -rf "$installed"
  # Moved, not copied: two apps with the same bundle id confuse Launch Services.
  mv "$app" "$installed"
  open "$installed"
  app=$installed
fi

echo "$app"
