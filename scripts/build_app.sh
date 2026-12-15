#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="reMarkable Exporter"
EXECUTABLE_NAME="RemarkableExporter"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "▶ Building release binary..."
cd "$ROOT_DIR"
swift build -c release --disable-sandbox

BIN_PATH="$(swift build -c release --disable-sandbox --show-bin-path)/$EXECUTABLE_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "✗ Binary not found at $BIN_PATH"
  exit 1
fi

echo "▶ Creating .app bundle at $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$EXECUTABLE_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

echo "▶ Generating AppIcon.icns..."
swift - "$RESOURCES_DIR/AppIcon.icns" <<'SWIFT'
import AppKit

let outPath = CommandLine.arguments[1]

func renderPNG(px: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    rep.size = NSSize(width: px, height: px)
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx

    let rect = NSRect(origin: .zero, size: NSSize(width: px, height: px))
    let corner = CGFloat(px) * 0.22
    let bgPath = NSBezierPath(roundedRect: rect.insetBy(dx: CGFloat(px) * 0.04, dy: CGFloat(px) * 0.04), xRadius: corner, yRadius: corner)

    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.14, green: 0.17, blue: 0.24, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.13, alpha: 1.0)
    )!
    gradient.draw(in: bgPath, angle: -90)

    // Paper sheet inside
    let sheetRect = NSRect(
        x: CGFloat(px) * 0.24,
        y: CGFloat(px) * 0.18,
        width: CGFloat(px) * 0.52,
        height: CGFloat(px) * 0.64
    )
    let sheetPath = NSBezierPath(roundedRect: sheetRect, xRadius: CGFloat(px) * 0.05, yRadius: CGFloat(px) * 0.05)
    NSColor.white.setFill()
    sheetPath.fill()

    // Subtle lines on sheet
    NSColor(calibratedWhite: 0.82, alpha: 1.0).setStroke()
    for i in 0..<3 {
        let y = sheetRect.maxY - CGFloat(px) * (0.16 + CGFloat(i) * 0.11)
        let line = NSBezierPath()
        line.lineWidth = max(1, CGFloat(px) * 0.025)
        line.move(to: NSPoint(x: sheetRect.minX + CGFloat(px) * 0.08, y: y))
        line.line(to: NSPoint(x: sheetRect.maxX - CGFloat(px) * 0.08, y: y))
        line.stroke()
    }

    // Blue export arrow badge
    let badgeSize = CGFloat(px) * 0.30
    let badgeRect = NSRect(
        x: sheetRect.maxX - badgeSize * 0.62,
        y: sheetRect.minY - badgeSize * 0.15,
        width: badgeSize,
        height: badgeSize
    )
    NSColor.systemBlue.setFill()
    NSBezierPath(ovalIn: badgeRect).fill()

    let arrow = NSBezierPath()
    arrow.lineWidth = max(1.5, CGFloat(px) * 0.04)
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor.white.setStroke()
    let cx = badgeRect.midX
    let cy = badgeRect.midY
    let r = badgeSize * 0.22
    arrow.move(to: NSPoint(x: cx, y: cy + r))
    arrow.line(to: NSPoint(x: cx, y: cy - r))
    arrow.move(to: NSPoint(x: cx - r * 0.75, y: cy - r * 0.25))
    arrow.line(to: NSPoint(x: cx, y: cy - r))
    arrow.line(to: NSPoint(x: cx + r * 0.75, y: cy - r * 0.25))
    arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    data.append(Data(bytes: &be, count: 4))
}

let chunks: [(String, Int)] = [
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

var icnsBody = Data()
for (code, px) in chunks {
    if let png = renderPNG(px: px) {
        icnsBody.append(contentsOf: code.utf8.prefix(4))
        appendUInt32BE(&icnsBody, UInt32(8 + png.count))
        icnsBody.append(png)
    }
}

var icns = Data("icns".utf8)
appendUInt32BE(&icns, UInt32(8 + icnsBody.count))
icns.append(icnsBody)
try icns.write(to: URL(fileURLWithPath: outPath))
SWIFT

rm -rf "$DIST_DIR/AppIcon.iconset"

echo "▶ Applying ad-hoc code signature..."
codesign --force --deep --sign - "$APP_DIR"

echo "✓ Done: $APP_DIR"
