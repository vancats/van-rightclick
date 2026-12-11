import AppKit

enum MenuIconFactory {
    private static var fileIconCache: [NewFileType: NSImage] = [:]
    private static var appIconCache: [String: NSImage] = [:]

    static func appIcon(forPath path: String) -> NSImage? {
        if let cached = appIconCache[path] {
            return cached
        }
        let raw = NSWorkspace.shared.icon(forFile: path)
        let canvas = NSSize(width: 16, height: 16)
        let resized = NSImage(size: canvas, flipped: false) { rect in
            raw.draw(in: rect)
            return true
        }
        resized.isTemplate = false
        appIconCache[path] = resized
        return resized
    }

    private static var isDarkMode: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle")?.lowercased() == "dark"
    }

    static func symbolIcon(_ name: String, fallback: String? = nil) -> NSImage? {
        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
        let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
            ?? fallback.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) }
        guard let base else { return nil }

        // FinderSync XPC drops isTemplate, so pre-tint for current system appearance.
        let tint: NSColor = isDarkMode
            ? NSColor(calibratedWhite: 0.96, alpha: 0.92)
            : NSColor(calibratedWhite: 0.14, alpha: 0.90)

        let canvas = NSSize(width: 16, height: 16)
        let rendered = NSImage(size: canvas, flipped: false) { rect in
            let maxSide: CGFloat = 14.5
            let srcSize = base.size
            let scale = min(maxSide / max(srcSize.width, 1), maxSide / max(srcSize.height, 1))
            let drawW = srcSize.width * scale
            let drawH = srcSize.height * scale
            let drawRect = NSRect(
                x: (rect.width - drawW) / 2.0,
                y: (rect.height - drawH) / 2.0,
                width: drawW,
                height: drawH
            )
            base.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            tint.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        rendered.isTemplate = false
        return rendered
    }

    static func fileTypeIcon(for type: NewFileType) -> NSImage {
        if let cached = fileIconCache[type] {
            return cached
        }
        let img = renderBadgeIcon(for: type)
        fileIconCache[type] = img
        return img
    }

    private static func renderBadgeIcon(for type: NewFileType) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { _ in
            // Document page shape
            let pageRect = NSRect(x: 2.5, y: 1.0, width: 11.0, height: 14.0)
            let fold: CGFloat = 3.2
            let page = NSBezierPath()
            page.move(to: NSPoint(x: pageRect.minX + 1.5, y: pageRect.minY))
            page.line(to: NSPoint(x: pageRect.maxX - 1.5, y: pageRect.minY))
            page.curve(
                to: NSPoint(x: pageRect.maxX, y: pageRect.minY + 1.5),
                controlPoint1: NSPoint(x: pageRect.maxX, y: pageRect.minY),
                controlPoint2: NSPoint(x: pageRect.maxX, y: pageRect.minY)
            )
            page.line(to: NSPoint(x: pageRect.maxX, y: pageRect.maxY - fold))
            page.line(to: NSPoint(x: pageRect.maxX - fold, y: pageRect.maxY))
            page.line(to: NSPoint(x: pageRect.minX + 1.5, y: pageRect.maxY))
            page.curve(
                to: NSPoint(x: pageRect.minX, y: pageRect.maxY - 1.5),
                controlPoint1: NSPoint(x: pageRect.minX, y: pageRect.maxY),
                controlPoint2: NSPoint(x: pageRect.minX, y: pageRect.maxY)
            )
            page.line(to: NSPoint(x: pageRect.minX, y: pageRect.minY + 1.5))
            page.curve(
                to: NSPoint(x: pageRect.minX + 1.5, y: pageRect.minY),
                controlPoint1: NSPoint(x: pageRect.minX, y: pageRect.minY),
                controlPoint2: NSPoint(x: pageRect.minX, y: pageRect.minY)
            )
            page.close()

            NSColor(calibratedWhite: 0.98, alpha: 1.0).setFill()
            page.fill()
            NSColor(calibratedWhite: 0.65, alpha: 0.8).setStroke()
            page.lineWidth = 0.75
            page.stroke()

            // Folded corner triangle
            let corner = NSBezierPath()
            corner.move(to: NSPoint(x: pageRect.maxX - fold, y: pageRect.maxY))
            corner.line(to: NSPoint(x: pageRect.maxX - fold, y: pageRect.maxY - fold))
            corner.line(to: NSPoint(x: pageRect.maxX, y: pageRect.maxY - fold))
            corner.close()
            NSColor(calibratedWhite: 0.84, alpha: 1.0).setFill()
            corner.fill()

            let (badgeColor, letter, isWPS): (NSColor, String, Bool) = {
                switch type {
                case .txt:
                    return (NSColor(calibratedRed: 0.44, green: 0.48, blue: 0.55, alpha: 1.0), "T", false)
                case .md:
                    return (NSColor(calibratedRed: 0.22, green: 0.26, blue: 0.34, alpha: 1.0), "M", false)
                case .docx:
                    return (NSColor(calibratedRed: 0.16, green: 0.34, blue: 0.68, alpha: 1.0), "W", false)
                case .xlsx:
                    return (NSColor(calibratedRed: 0.13, green: 0.49, blue: 0.29, alpha: 1.0), "X", false)
                case .pptx:
                    return (NSColor(calibratedRed: 0.82, green: 0.31, blue: 0.16, alpha: 1.0), "P", false)
                case .wps:
                    return (NSColor(calibratedRed: 0.22, green: 0.49, blue: 0.96, alpha: 1.0), "W", true)
                case .et:
                    return (NSColor(calibratedRed: 0.16, green: 0.69, blue: 0.42, alpha: 1.0), "S", true)
                case .dps:
                    return (NSColor(calibratedRed: 0.93, green: 0.40, blue: 0.20, alpha: 1.0), "P", true)
                }
            }()

            // Subtle lines on page for txt/md, or colored badge on bottom-left for office/wps
            if type == .txt {
                NSColor(calibratedWhite: 0.68, alpha: 0.9).setFill()
                NSRect(x: 4.5, y: 8.8, width: 5.5, height: 1.0).fill()
                NSRect(x: 4.5, y: 6.4, width: 7.0, height: 1.0).fill()
                NSRect(x: 4.5, y: 4.0, width: 4.8, height: 1.0).fill()
            } else {
                let badgeRect = isWPS
                    ? NSRect(x: 1.0, y: 2.2, width: 8.8, height: 8.4)
                    : NSRect(x: 1.0, y: 2.2, width: 9.2, height: 8.4)
                let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 2.0, yRadius: 2.0)
                badgeColor.setFill()
                badgePath.fill()

                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 6.6, weight: .bold),
                    .foregroundColor: NSColor.white,
                ]
                let str = NSAttributedString(string: letter, attributes: attrs)
                let textSize = str.size()
                let tx = badgeRect.minX + (badgeRect.width - textSize.width) / 2.0
                let ty = badgeRect.minY + (badgeRect.height - textSize.height) / 2.0 - 0.2
                str.draw(at: NSPoint(x: tx, y: ty))
            }

            return true
        }
        image.isTemplate = false
        return image
    }
}
