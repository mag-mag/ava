#!/usr/bin/env swift
import AppKit
import CoreGraphics

// Generates a Liquid Glass Voice Orb macOS AppIcon (.iconset PNGs)
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.iconset"
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let sizes: [(name: String, px: Int)] = [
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

func renderIcon(size px: Int) -> Data? {
    let s = CGFloat(px)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    // Squircle macOS icon canvas
    let pad = s * 0.08
    let rect = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let corner = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Ethereal frosted backdrop gradient (pearl -> soft lavender -> ice sky)
    let bgColors = [
        CGColor(red: 0.97, green: 0.95, blue: 1.00, alpha: 1.0),
        CGColor(red: 0.89, green: 0.86, blue: 0.99, alpha: 1.0),
        CGColor(red: 0.84, green: 0.94, blue: 1.00, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [])
    }

    // Soft glowing rose/lilac ambient halo behind orb
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let haloColors = [
        CGColor(red: 0.97, green: 0.60, blue: 0.79, alpha: 0.65),
        CGColor(red: 0.72, green: 0.60, blue: 1.00, alpha: 0.35),
        CGColor(red: 0.56, green: 0.87, blue: 1.00, alpha: 0.0)
    ] as CFArray
    if let halo = CGGradient(colorsSpace: colorSpace, colors: haloColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawRadialGradient(halo, startCenter: center, startRadius: s * 0.05, endCenter: center, endRadius: s * 0.44, options: [])
    }

    // Main convex Liquid Glass Orb
    let orbRadius = s * 0.31
    let orbRect = CGRect(x: center.x - orbRadius, y: center.y - orbRadius, width: orbRadius * 2, height: orbRadius * 2)
    ctx.saveGState()
    ctx.addEllipse(in: orbRect)
    ctx.clip()

    let orbColors = [
        CGColor(red: 0.98, green: 0.67, blue: 0.83, alpha: 0.95),
        CGColor(red: 0.72, green: 0.60, blue: 1.00, alpha: 0.95),
        CGColor(red: 0.46, green: 0.84, blue: 1.00, alpha: 0.95)
    ] as CFArray
    if let orbGrad = CGGradient(colorsSpace: colorSpace, colors: orbColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(orbGrad, start: CGPoint(x: orbRect.minX, y: orbRect.maxY), end: CGPoint(x: orbRect.maxX, y: orbRect.minY), options: [])
    }

    // Glossy top-left dome specular highlight
    let specCenter = CGPoint(x: center.x - orbRadius * 0.22, y: center.y + orbRadius * 0.30)
    let specColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.88),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let specGrad = CGGradient(colorsSpace: colorSpace, colors: specColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(specGrad, startCenter: specCenter, startRadius: 0, endCenter: specCenter, endRadius: orbRadius * 0.85, options: [])
    }
    ctx.restoreGState()

    // Crisp specular orb rim
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.82))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokeEllipse(in: orbRect)

    // 5-bar calm liquid voice waveform inside orb
    let barHeights: [CGFloat] = [0.28, 0.56, 0.84, 0.56, 0.28]
    let barWidth = s * 0.036
    let gap = s * 0.026
    let totalW = CGFloat(barHeights.count) * barWidth + CGFloat(barHeights.count - 1) * gap
    let startX = center.x - totalW / 2
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
    for (i, hFrac) in barHeights.enumerated() {
        let h = orbRadius * 0.92 * hFrac
        let x = startX + CGFloat(i) * (barWidth + gap)
        let y = center.y - h / 2
        let r = CGRect(x: x, y: y, width: barWidth, height: h)
        let p = CGPath(roundedRect: r, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.addPath(p)
        ctx.fillPath()
    }

    // Outer glass squircle specular border
    ctx.restoreGState()
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))
    ctx.setLineWidth(max(1.0, s * 0.014))
    ctx.strokePath()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

for item in sizes {
    if let png = renderIcon(size: item.px) {
        try png.write(to: URL(fileURLWithPath: "\(outDir)/\(item.name)"))
    }
}
print("Generated iconset in \(outDir)")
