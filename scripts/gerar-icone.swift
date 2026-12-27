// Desenha Resources/AppIcon.icns. Uso: xcrun swift scripts/gerar-icone.swift
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// As figuras são desenhadas aqui porque a licença dos SF Symbols proíbe usá-los em ícones de app.
// Coordenadas de -1 a 1, com y para cima.

func spade() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 0, y: 1))
    path.curve(to: NSPoint(x: 0.88, y: -0.18), controlPoint1: NSPoint(x: 0.2, y: 0.62), controlPoint2: NSPoint(x: 0.88, y: 0.32))
    path.curve(to: NSPoint(x: 0.1, y: -0.38), controlPoint1: NSPoint(x: 0.88, y: -0.72), controlPoint2: NSPoint(x: 0.3, y: -0.76))
    path.curve(to: NSPoint(x: 0.4, y: -0.95), controlPoint1: NSPoint(x: 0.12, y: -0.7), controlPoint2: NSPoint(x: 0.22, y: -0.88))
    path.line(to: NSPoint(x: -0.4, y: -0.95))
    path.curve(to: NSPoint(x: -0.1, y: -0.38), controlPoint1: NSPoint(x: -0.22, y: -0.88), controlPoint2: NSPoint(x: -0.12, y: -0.7))
    path.curve(to: NSPoint(x: -0.88, y: -0.18), controlPoint1: NSPoint(x: -0.3, y: -0.76), controlPoint2: NSPoint(x: -0.88, y: -0.72))
    path.curve(to: NSPoint(x: 0, y: 1), controlPoint1: NSPoint(x: -0.88, y: 0.32), controlPoint2: NSPoint(x: -0.2, y: 0.62))
    return path
}

func lamp() -> NSBezierPath {
    let path = NSBezierPath(ovalIn: NSRect(x: -0.46, y: -0.46, width: 0.92, height: 0.92))
    for i in 0..<8 {
        let ray = NSBezierPath(roundedRect: NSRect(x: -0.07, y: 0.64, width: 0.14, height: 0.3), xRadius: 0.07, yRadius: 0.07)
        ray.transform(using: AffineTransform(rotationByDegrees: CGFloat(i) * 45))
        path.append(ray)
    }
    return path
}

func grid() -> NSBezierPath {
    let path = NSBezierPath()
    for row in -1...1 {
        for column in -1...1 where (row + column) % 2 == 0 {
            path.append(NSBezierPath(
                roundedRect: NSRect(x: CGFloat(column) * 0.62 - 0.26, y: CGFloat(row) * 0.62 - 0.26, width: 0.52, height: 0.52),
                xRadius: 0.12, yRadius: 0.12))
        }
    }
    return path
}

func pawn() -> NSBezierPath {
    let path = NSBezierPath(ovalIn: NSRect(x: -0.36, y: 0.2, width: 0.72, height: 0.72))
    path.append(NSBezierPath(roundedRect: NSRect(x: -0.46, y: 0.06, width: 0.92, height: 0.2), xRadius: 0.1, yRadius: 0.1))
    path.append(NSBezierPath(roundedRect: NSRect(x: -0.7, y: -0.92, width: 1.4, height: 0.3), xRadius: 0.12, yRadius: 0.12))
    let body = NSBezierPath()
    body.move(to: NSPoint(x: -0.22, y: 0.12))
    body.curve(to: NSPoint(x: -0.52, y: -0.7), controlPoint1: NSPoint(x: -0.2, y: -0.3), controlPoint2: NSPoint(x: -0.32, y: -0.55))
    body.line(to: NSPoint(x: 0.52, y: -0.7))
    body.curve(to: NSPoint(x: 0.22, y: 0.12), controlPoint1: NSPoint(x: 0.32, y: -0.55), controlPoint2: NSPoint(x: 0.2, y: -0.3))
    body.close()
    path.append(body)
    return path
}

func draw(_ side: CGFloat) {
    let u = side / 1024
    let plate = NSBezierPath(roundedRect: NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u),
                             xRadius: 186 * u, yRadius: 186 * u)
    NSGradient(starting: color(0x5E9C8C), ending: color(0x2F5F66))!.draw(in: plate, angle: -90)

    let tiles: [(shape: NSBezierPath, column: CGFloat, row: CGFloat, paper: NSColor)] = [
        (spade(), 0, 1, color(0xFDFCF8, 0.94)), (lamp(), 1, 1, color(0xFFE59A)),
        (grid(), 0, 0, color(0xFDFCF8, 0.94)), (pawn(), 1, 0, color(0xFDFCF8, 0.94)),
    ]
    for (shape, column, row, paper) in tiles {
        let tile = NSRect(x: (212 + column * 312) * u, y: (212 + row * 312) * u, width: 288 * u, height: 288 * u)
        paper.setFill()
        NSBezierPath(roundedRect: tile, xRadius: 66 * u, yRadius: 66 * u).fill()
        var place = AffineTransform(translationByX: tile.midX, byY: tile.midY)
        place.scale(86 * u)
        shape.transform(using: place)
        color(0x2C4A50).setFill()
        shape.fill()
    }
}

let folder = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw(CGFloat(pixels))
        NSGraphicsContext.current?.flushGraphics()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
    }
}
let tool = try Process.run(URL(filePath: "/usr/bin/iconutil"),
                           arguments: ["-c", "icns", folder.path, "-o", "Resources/AppIcon.icns"])
tool.waitUntilExit()
exit(tool.terminationStatus)
