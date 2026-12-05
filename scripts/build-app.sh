#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Cal Lookahead"
BUNDLE_ID="com.toddsherman.CalLookahead"
BUILD_DIR="$PROJECT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building release binary..."
cd "$PROJECT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/CalLookahead"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "Assembling $APP_NAME.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/CalLookahead"
chmod +x "$MACOS_DIR/CalLookahead"

# Generate clean minimalist macOS calendar app icon (.icns)
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" << 'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let sizes: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in sizes {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(px),
        pixelsHigh: Int(px),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { continue }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let pad = px * 0.08
    let rect = NSRect(x: pad, y: pad, width: px - pad * 2, height: px - pad * 2)
    let radius = px * 0.22
    let card = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    // Crisp white card background
    NSColor(calibratedWhite: 0.98, alpha: 1.0).setFill()
    card.fill()

    // Subtle dark top header band
    NSGraphicsContext.current?.cgContext.saveGState()
    card.addClip()
    let headerH = rect.height * 0.28
    let headerRect = NSRect(x: rect.minX, y: rect.maxY - headerH, width: rect.width, height: headerH)
    NSColor(calibratedRed: 0.14, green: 0.15, blue: 0.18, alpha: 1.0).setFill()
    headerRect.fill()
    NSGraphicsContext.current?.cgContext.restoreGState()

    // Crisp card border
    NSColor(calibratedWhite: 0.15, alpha: 0.18).setStroke()
    card.lineWidth = max(1.0, px * 0.018)
    card.stroke()

    // Signature blue rounded square + minimalist 3-row mini calendar dots inside
    let bodyH = rect.height - headerH
    let cols = 5
    let rows = 3
    let cellW = (rect.width * 0.76) / CGFloat(cols)
    let cellH = (bodyH * 0.72) / CGFloat(rows)
    let startX = rect.minX + rect.width * 0.12
    let startY = rect.minY + bodyH * 0.14

    for r in 0..<rows {
        for c in 0..<cols {
            let dotW = cellW * 0.52
            let dotH = cellH * 0.48
            let x = startX + CGFloat(c) * cellW + (cellW - dotW) * 0.5
            let y = startY + CGFloat(rows - 1 - r) * cellH + (cellH - dotH) * 0.5
            let dotRect = NSRect(x: x, y: y, width: dotW, height: dotH)
            let dotPath = NSBezierPath(roundedRect: dotRect, xRadius: dotH * 0.28, yRadius: dotH * 0.28)
            if r == 1 && c == 2 {
                NSColor(calibratedRed: 0.12, green: 0.51, blue: 1.0, alpha: 1.0).setFill()
            } else if c == 0 || c == 4 {
                NSColor(calibratedWhite: 0.72, alpha: 1.0).setFill()
            } else {
                NSColor(calibratedWhite: 0.22, alpha: 1.0).setFill()
            }
            dotPath.fill()
        }
    }

    NSGraphicsContext.restoreGraphicsState()

    if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: URL(fileURLWithPath: "\(outDir)/\(filename)"))
    }
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>CalLookahead</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "Ad-hoc signing $APP_NAME.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built successfully: $APP_BUNDLE"

if [[ "${1:-}" == "install" ]]; then
    INSTALL_DEST="/Applications/$APP_NAME.app"
    echo "Installing to $INSTALL_DEST..."
    pkill -x CalLookahead 2>/dev/null || true
    rm -rf "$INSTALL_DEST"
    cp -R "$APP_BUNDLE" "$INSTALL_DEST"
    open "$INSTALL_DEST"
    echo "Installed and launched $INSTALL_DEST"
fi
