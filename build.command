#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
export DEVELOPER_DIR="$(xcode-select -p)"
mkdir -p build dist
app="${1:-dist/TokenDot.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Web"
if [[ ! -e build/TokenDot.icns || Tools/Icon.swift -nt build/TokenDot.icns ]]; then
  xcrun swift Tools/Icon.swift build/TokenDot.iconset
  iconutil -c icns build/TokenDot.iconset -o build/TokenDot.icns
fi
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
cp build/TokenDot.icns "$app/Contents/Resources/"
cp Web/{index.html,widget.js,data.js,limits.js,style.css} "$app/Contents/Resources/Web/"
archs=(${=ARCHS:-arm64 x86_64})
bins=()
testargs=()
if [[ ${TESTING:-0} = 1 ]]; then
  testargs=(-D TESTING Tests/WebChecks.swift Tests/Preview.swift)
fi
for arch in "${archs[@]}"; do
  xcrun swiftc -swift-version 5 -parse-as-library -O -target "$arch-apple-macosx14.0" -sdk "$(xcrun --sdk macosx --show-sdk-path)" -framework WebKit -framework AppKit -framework ServiceManagement Sources/*.swift "${testargs[@]}" -o "build/TokenDot-$arch"
  bins+=("build/TokenDot-$arch")
done
xcrun lipo -create "${bins[@]}" -output "$app/Contents/MacOS/TokenDot"
codesign --force --sign - --options runtime "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
