#!/bin/bash
# Build for the host Mac. No pre-existing app, model account, or global pip install.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
arch="$(uname -m)"
if [[ "$(uname -s)" != Darwin || ! "$arch" =~ ^(arm64|x86_64)$ ]]; then
    echo 'PaperAlong requires macOS on Apple silicon or Intel.' >&2
    exit 1
fi
xcrun --find swiftc >/dev/null
/usr/bin/python3 -I -c 'import sys; assert sys.version_info >= (3,9), "Python 3.9+ required"'
mkdir -p build
stage="$(mktemp -d "$root/build/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/伴读.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"

# Install only the pinned wheel, outside the system Python environment.
/usr/bin/python3 -I -m pip install --disable-pip-version-check --no-compile \
    --only-binary=:all: --no-deps --require-hashes -r requirements.txt --target "$stage/python"
cp -R "$stage/python"/pymupdf "$stage/python"/pymupdf-*.dist-info "$resources/"
cp Source/Info.plist "$app/Contents/"
cp Source/*.py Source/{AppIcon.icns,Agent.md,AGENTS.md} "$resources/"
cp -R Source/Math "$resources/"
for notice in LICENSE THIRD_PARTY_NOTICES.md; do
    if [[ -f "$notice" ]]; then cp "$notice" "$resources/"; fi
done
# The CLI adds only its own directory to the isolated system interpreter.
sed '1s|^#!/usr/bin/python3$|#!/usr/bin/python3 -I|' Source/bandu > "$resources/bandu"
chmod 755 "$resources/bandu"

echo "Building PaperAlong for ${arch}..."
xcrun swiftc -Osize -whole-module-optimization -swift-version 5 \
    -target "$arch-apple-macosx14.0" -o "$app/Contents/MacOS/Bandu" Source/*.swift \
    -framework SwiftUI -framework AppKit -framework PDFKit -framework WebKit
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
BANDU_HOME="$stage/probe" "$resources/bandu" prompt >/dev/null
# Replace only the generated app after compilation and verification succeed.
if [[ -e build/伴读.app ]]; then mv build/伴读.app "$stage/previous.app"; fi
mv "$app" build/伴读.app
echo 'Built build/伴读.app'
