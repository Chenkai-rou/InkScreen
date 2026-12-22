#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/root/InkScreen.app/Contents
mkdir -p "$app/MacOS" "$app/Resources" ../../outputs
cp Info.plist "$app"
cp -R InkScreen.icns ink-screen "$app/Resources/"
for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target "$arch-apple-macosx14.2" Reader.swift Bridge.swift -o "build/reader-$arch"
    swiftc -O -swift-version 5 -target "$arch-apple-macosx14.2" main.swift Ink.swift Bridge.swift Connect.swift -o "build/ink-$arch"
done
lipo -create build/reader-{arm64,x86_64} -output "$app/MacOS/ink-reader"
lipo -create build/ink-{arm64,x86_64} -output "$app/MacOS/InkScreen"
codesign -fs - "$app/MacOS/ink-reader"
codesign -fs - build/root/InkScreen.app
pkgbuild --analyze --root build/root build/components.plist
plutil -replace 0.BundleIsRelocatable -bool false build/components.plist
pkgbuild --root build/root --component-plist build/components.plist --identifier local.inkscreen.codex.pkg --version 1.1 --install-location /Applications build/InkScreen-component.pkg
productbuild --distribution distribution.xml --package-path build --resources resources ../../outputs/InkScreen-1.1-macOS-Universal.pkg
