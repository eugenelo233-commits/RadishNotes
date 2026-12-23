#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p .build
sources=(Sources/*.swift)
sources=(${sources:#Sources/main.swift})
xcrun swiftc -swift-version 5 -sdk "$(xcrun --show-sdk-path)" -target arm64-apple-macosx14.0 -module-cache-path .build/ModuleCache "${sources[@]}" Tests/Editor/main.swift -o .build/EditorTests -framework AppKit -framework SwiftUI -framework Carbon
# Window integration constructs the notification scheduler, which requires a bundle.
BUNDLE="$PWD/.build/EditorChecks.app"
mkdir -p "$BUNDLE/Contents/MacOS"
cp .build/EditorTests "$BUNDLE/Contents/MacOS/EditorTests"
cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.radishnotes.editorchecks</string><key>CFBundleExecutable</key><string>EditorTests</string><key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/></dict></plist>
PLIST
mkdir -p "$BUNDLE/Contents/Resources"
rsync -a --delete --delete-excluded --exclude='*-poses.png' Resources/Companions/ "$BUNDLE/Contents/Resources/Companions/"
codesign --force --sign - "$BUNDLE"
RADISH_DATA_DIR="$PWD/.build/editor-test-data" "$BUNDLE/Contents/MacOS/EditorTests"
