#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="RightClick"
BUNDLE_ID="me.vancats.rightclick"
EXT_NAME="RightClickFinderSync"
EXT_BUNDLE_ID="${BUNDLE_ID}.finder-sync"
VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"

BUILD_DIR="$ROOT_DIR/build"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
PLUGINS_DIR="$CONTENTS_DIR/PlugIns"
EXT_BUNDLE="$PLUGINS_DIR/${EXT_NAME}.appex"
EXT_CONTENTS_DIR="$EXT_BUNDLE/Contents"
EXT_MACOS_DIR="$EXT_CONTENTS_DIR/MacOS"
EXT_RESOURCES_DIR="$EXT_CONTENTS_DIR/Resources"
APP_TEMPLATES_DIR="$RESOURCES_DIR/Templates"

MAKE_ZIP=0
RUN_TESTS=0
for arg in "$@"; do
  case "$arg" in
    --zip) MAKE_ZIP=1 ;;
    --self-test) RUN_TESTS=1 ;;
  esac
done

rm -rf "$BUILD_DIR" "$APP_BUNDLE"
mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR" "$APP_TEMPLATES_DIR" "$EXT_MACOS_DIR" "$EXT_RESOURCES_DIR"

if [[ "$RUN_TESTS" == "1" ]]; then
  echo "[0/6] Running unit tests..."
  swiftc \
    -parse-as-library \
    -framework AppKit \
    -framework Foundation \
    "$ROOT_DIR/Sources/Shared/Models.swift" \
    "$ROOT_DIR/Sources/Shared/FileOperations.swift" \
    "$ROOT_DIR/Sources/App/AppSettingsStore.swift" \
    "$ROOT_DIR/Sources/App/UpdateManager.swift" \
    "$ROOT_DIR/Tests/run_tests.swift" \
    -o "$BUILD_DIR/run_tests"
  "$BUILD_DIR/run_tests"
fi

echo "[1/6] Compiling host app (${APP_NAME} v${VERSION})..."
swiftc \
  -O \
  -parse-as-library \
  -framework AppKit \
  -framework SwiftUI \
  -framework Foundation \
  "$ROOT_DIR/Sources/Shared/Models.swift" \
  "$ROOT_DIR/Sources/Shared/FileOperations.swift" \
  "$ROOT_DIR/Sources/App/AppSettingsStore.swift" \
  "$ROOT_DIR/Sources/App/UpdateManager.swift" \
  "$ROOT_DIR/Sources/App/PreferencesView.swift" \
  "$ROOT_DIR/Sources/App/AppDelegate.swift" \
  -o "$MACOS_DIR/$APP_NAME"

echo "[2/6] Compiling FinderSync extension (${EXT_NAME})..."
swiftc \
  -O \
  -parse-as-library \
  -application-extension \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -framework AppKit \
  -framework FinderSync \
  -framework Foundation \
  "$ROOT_DIR/Sources/Shared/Models.swift" \
  "$ROOT_DIR/Sources/Shared/FileOperations.swift" \
  "$ROOT_DIR/Sources/FinderSync/MenuIconFactory.swift" \
  "$ROOT_DIR/Sources/FinderSync/FinderSync.swift" \
  -o "$EXT_MACOS_DIR/$EXT_NAME"

echo "[3/6] Generating Office/WPS blank templates..."
python3 - "$APP_TEMPLATES_DIR" <<'PY'
import os, sys, zipfile

out_dir = sys.argv[1]

def write_zip(path, files):
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for name, content in files.items():
            zf.writestr(name, content)

# Minimal valid Word (.docx)
docx_files = {
    "[Content_Types].xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>'
    ),
    "_rels/.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>'
    ),
    "word/document.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body><w:p/><w:sectPr/></w:body>'
        '</w:document>'
    ),
}
write_zip(os.path.join(out_dir, "template.docx"), docx_files)
write_zip(os.path.join(out_dir, "template.wps"), docx_files)

# Minimal valid Excel (.xlsx)
xlsx_files = {
    "[Content_Types].xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>'
    ),
    "_rels/.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>'
    ),
    "xl/workbook.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>'
    ),
    "xl/_rels/workbook.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>'
    ),
    "xl/worksheets/sheet1.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData/>'
        '</worksheet>'
    ),
}
write_zip(os.path.join(out_dir, "template.xlsx"), xlsx_files)
write_zip(os.path.join(out_dir, "template.et"), xlsx_files)

# Minimal valid PowerPoint (.pptx)
pptx_files = {
    "[Content_Types].xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
        '<Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>'
        '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
        '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
        '</Types>'
    ),
    "_rels/.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>'
        '</Relationships>'
    ),
    "ppt/presentation.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst>'
        '<p:sldSz cx="12192000" cy="6858000"/>'
        '<p:notesSz cx="6858000" cy="9144000"/>'
        '</p:presentation>'
    ),
    "ppt/_rels/presentation.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>'
        '</Relationships>'
    ),
    "ppt/slides/slide1.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>'
        '</p:sld>'
    ),
    "ppt/slides/_rels/slide1.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        '</Relationships>'
    ),
    "ppt/slideLayouts/slideLayout1.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank">'
        '<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>'
        '</p:sldLayout>'
    ),
    "ppt/slideLayouts/_rels/slideLayout1.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>'
        '</Relationships>'
    ),
    "ppt/slideMasters/slideMaster1.xml": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">'
        '<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>'
        '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
        '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
        '</p:sldMaster>'
    ),
    "ppt/slideMasters/_rels/slideMaster1.xml.rels": (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        '</Relationships>'
    ),
}
write_zip(os.path.join(out_dir, "template.pptx"), pptx_files)
write_zip(os.path.join(out_dir, "template.dps"), pptx_files)
PY

echo "[4/6] Generating native AppIcon.icns..."
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments[1]
let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, size) in specs {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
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

    let inset = s * 0.08
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: s * 0.225, yRadius: s * 0.225)
    NSGradient(colors: [
        NSColor(calibratedRed: 0.14, green: 0.36, blue: 0.72, alpha: 1.0),
        NSColor(calibratedRed: 0.09, green: 0.19, blue: 0.44, alpha: 1.0),
        NSColor(calibratedRed: 0.06, green: 0.10, blue: 0.24, alpha: 1.0),
    ])!.draw(in: bgPath, angle: -55)

    NSColor.white.withAlphaComponent(0.22).setStroke()
    bgPath.lineWidth = max(1, s * 0.016)
    bgPath.stroke()

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.02)
    shadow.shadowBlurRadius = s * 0.04

    // Context menu card
    let cardRect = NSRect(x: s * 0.36, y: s * 0.20, width: s * 0.43, height: s * 0.56)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: s * 0.065, yRadius: s * 0.065)
    NSColor(calibratedWhite: 0.98, alpha: 0.96).setFill()
    cardPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Highlighted menu row inside card
    let hiRect = NSRect(x: cardRect.minX + s * 0.04, y: cardRect.maxY - s * 0.17, width: cardRect.width - s * 0.08, height: s * 0.10)
    NSColor(calibratedRed: 0.16, green: 0.52, blue: 0.98, alpha: 1.0).setFill()
    NSBezierPath(roundedRect: hiRect, xRadius: s * 0.028, yRadius: s * 0.028).fill()

    // Menu lines
    NSColor(calibratedWhite: 0.72, alpha: 1.0).setFill()
    for i in 0..<3 {
        let y = cardRect.maxY - s * (0.28 + CGFloat(i) * 0.105)
        let w = cardRect.width * (i == 1 ? 0.55 : 0.72)
        let lineRect = NSRect(x: cardRect.minX + s * 0.055, y: y, width: w, height: s * 0.042)
        NSBezierPath(roundedRect: lineRect, xRadius: s * 0.02, yRadius: s * 0.02).fill()
    }

    // Crisp pointer cursor on left
    let cursor = NSBezierPath()
    cursor.move(to: NSPoint(x: s * 0.21, y: s * 0.77))
    cursor.line(to: NSPoint(x: s * 0.21, y: s * 0.39))
    cursor.line(to: NSPoint(x: s * 0.30, y: s * 0.48))
    cursor.line(to: NSPoint(x: s * 0.37, y: s * 0.34))
    cursor.line(to: NSPoint(x: s * 0.43, y: s * 0.37))
    cursor.line(to: NSPoint(x: s * 0.36, y: s * 0.51))
    cursor.line(to: NSPoint(x: s * 0.47, y: s * 0.51))
    cursor.close()

    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.white.setFill()
    cursor.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.30, alpha: 0.85).setStroke()
    cursor.lineWidth = max(1, s * 0.018)
    cursor.stroke()

    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
}
SWIFT
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

echo "[5/6] Writing Info.plist & PkgInfo..."
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"
cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

cat > "$EXT_CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>RightClick 访达扩展</string>
    <key>CFBundleExecutable</key>
    <string>${EXT_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${EXT_BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${EXT_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionAttributes</key>
        <dict/>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.FinderSync</string>
        <key>NSExtensionPrincipalClass</key>
        <string>FinderSync</string>
    </dict>
</dict>
</plist>
PLIST

EXT_ENTITLEMENTS="$BUILD_DIR/FinderSync.entitlements"
cat > "$EXT_ENTITLEMENTS" <<'ENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key>
    <array>
        <string>/Library/Application Support/RightClick/</string>
    </array>
</dict>
</plist>
ENT

echo "[6/6] Signing extension & host app bundle..."
SIGN_ID="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_ID" ]]; then
  if security find-identity -v -p codesigning 2>/dev/null | grep -q '"VanCats Local Sign"'; then
    SIGN_ID="VanCats Local Sign"
  elif security find-identity -p codesigning 2>/dev/null | grep -q '"VanCats Local Sign"'; then
    SIGN_ID="VanCats Local Sign"
  else
    SIGN_ID="-"
  fi
fi
echo "Using signing identity: $SIGN_ID"
codesign --force --entitlements "$EXT_ENTITLEMENTS" --sign "$SIGN_ID" "$EXT_BUNDLE"
codesign --force --sign "$SIGN_ID" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_BUNDLE" >/dev/null 2>&1 || true

if [[ "$MAKE_ZIP" == "1" ]]; then
  ZIP_PATH="$DIST_DIR/${APP_NAME}.zip"
  rm -f "$ZIP_PATH" "${ZIP_PATH}.sha256"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"
  shasum -a 256 "$ZIP_PATH" > "${ZIP_PATH}.sha256"
  echo "Packaged: $ZIP_PATH"
fi

echo "Built: $APP_BUNDLE"
