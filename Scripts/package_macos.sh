#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/Users/ldr/.gemini/antigravity/scratch/SparkExamApple"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/SparkExamApple.app"
DMG_PATH="$DIST_DIR/SparkExamApple-macOS.dmg"
STAGING_DIR="/tmp/spark_dmg_staging"

export HOME="/tmp/swift_home"
export CLANG_MODULE_CACHE_PATH="/tmp/clang_cache"
export SWIFT_MODULECACHE_PATH="/tmp/swift_cache"
export TMPDIR="/tmp"
mkdir -p "$HOME" "$CLANG_MODULE_CACHE_PATH" "$SWIFT_MODULECACHE_PATH" "$DIST_DIR"

echo "==> 1. 生成 AppIcon.icns"
cat << 'SWIFT' > /tmp/gen_icon.swift
import AppKit
import CoreGraphics

let size = CGSize(width: 1024, height: 1024)
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: 1024,
    pixelsHigh: 1024,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let rect = CGRect(origin: .zero, size: size)
let bgPath = CGPath(roundedRect: rect.insetBy(dx: 48, dy: 48), cornerWidth: 220, cornerHeight: 220, transform: nil)
ctx.addPath(bgPath)
ctx.clip()

let cs = CGColorSpaceCreateDeviceRGB()
let colors = [
    CGColor(red: 0.94, green: 0.19, blue: 0.34, alpha: 1.0),
    CGColor(red: 0.72, green: 0.08, blue: 0.25, alpha: 1.0)
] as CFArray
let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])

// Draw subtle glass highlight ring
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35))
ctx.setLineWidth(14)
ctx.addPath(bgPath)
ctx.strokePath()

// Draw SF Symbol flame.fill in center
if let symbol = NSImage(systemSymbolName: "flame.fill", accessibilityDescription: nil) {
    let config = NSImage.SymbolConfiguration(pointSize: 520, weight: .bold)
    if let configured = symbol.withSymbolConfiguration(config) {
        let imgSize = configured.size
        let drawRect = CGRect(
            x: (1024 - imgSize.width) / 2,
            y: (1024 - imgSize.height) / 2,
            width: imgSize.width,
            height: imgSize.height
        )
        NSColor.white.setFill()
        configured.draw(in: drawRect)
    }
}
NSGraphicsContext.restoreGraphicsState()

let pngData = rep.representation(using: .png, properties: [:])!
try pngData.write(to: URL(fileURLWithPath: "/tmp/SparkAppIcon.png"))
SWIFT

swift -module-cache-path "$SWIFT_MODULECACHE_PATH" /tmp/gen_icon.swift

ICONSET_DIR="/tmp/SparkAppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"
sips -z 32 32     /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -z 64 64     /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -z 128 128   /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -z 256 256   /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -z 256 256   /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -z 512 512   /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -z 512 512   /tmp/SparkAppIcon.png --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
cp -f /tmp/SparkAppIcon.png "$ICONSET_DIR/icon_512x512@2x.png"

python3 - "$ICONSET_DIR" "$PROJECT_DIR/Resources/AppIcon.icns" << 'PY'
import pathlib, struct, sys
iconset = pathlib.Path(sys.argv[1])
out_path = pathlib.Path(sys.argv[2])
chunks = [
    (b"ic11", iconset / "icon_16x16@2x.png"),
    (b"ic12", iconset / "icon_32x32@2x.png"),
    (b"ic07", iconset / "icon_128x128.png"),
    (b"ic13", iconset / "icon_128x128@2x.png"),
    (b"ic08", iconset / "icon_256x256.png"),
    (b"ic14", iconset / "icon_256x256@2x.png"),
    (b"ic09", iconset / "icon_512x512.png"),
    (b"ic10", iconset / "icon_512x512@2x.png"),
]
body = bytearray()
for tag, p in chunks:
    data = p.read_bytes()
    body += tag + struct.pack(">I", 8 + len(data)) + data
header = b"icns" + struct.pack(">I", 8 + len(body))
out_path.write_bytes(bytes(header) + bytes(body))
print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")
PY

echo "==> 2. 生成 macOS + iOS 双平台 XcodeGen 工程"
"$PROJECT_DIR/Tools/bin/xcodegen" generate --spec "$PROJECT_DIR/project.yml" --project "$PROJECT_DIR"

echo "==> 3. 编译 Release 二进制"
swift build --disable-sandbox -c release --package-path "$PROJECT_DIR" \
  -Xswiftc -module-cache-path -Xswiftc "$SWIFT_MODULECACHE_PATH" \
  -Xcc -fmodules-cache-path="$CLANG_MODULE_CACHE_PATH"

BIN_PATH="$(swift build --disable-sandbox -c release --package-path "$PROJECT_DIR" --show-bin-path)/SparkExamApple"

echo "==> 4. 组装 .app Bundle"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp -f "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/SparkExamApple"
chmod +x "$APP_BUNDLE/Contents/MacOS/SparkExamApple"
cp -Rf "$PROJECT_DIR/Resources/." "$APP_BUNDLE/Contents/Resources/"

cat << 'PLIST' > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>薪火备考</string>
    <key>CFBundleExecutable</key>
    <string>SparkExamApple</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.sparkexam.apple.mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>SparkExamApple</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.4.0</string>
    <key>CFBundleVersion</key>
    <string>10</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.education</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

echo "==> 5. Ad-hoc 签名 .app"
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> 6. 打包 macOS .dmg 安装镜像"
rm -f "$DMG_PATH"
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"
cp -Rf "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

if "$PROJECT_DIR/Tools/bin/create-dmg" \
  --volname "薪火备考" \
  --window-pos 200 120 \
  --window-size 640 400 \
  --icon-size 100 \
  --app-drop-link 460 185 \
  --no-internet-enable \
  "$DMG_PATH" \
  "$STAGING_DIR" 2>/dev/null; then
  echo "create-dmg succeeded"
else
  echo "create-dmg fallback to native hdiutil"
  hdiutil create -volname "薪火备考" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG_PATH"
fi

echo "==> 打包完成：$APP_BUNDLE & $DMG_PATH"
SWIFT_DONE=1
