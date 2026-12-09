#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: generate-icons.swift <source-image> <resources-dir>\n", stderr)
    exit(1)
}

let sourceURL = URL(fileURLWithPath: args[1])
let resourcesDir = URL(fileURLWithPath: args[2], isDirectory: true)

guard let sourceImage = NSImage(contentsOf: sourceURL),
      let sourceCG = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Error: failed to load source image at \(sourceURL.path)\n", stderr)
    exit(1)
}

// Crop to centered square if needed
let srcW = sourceCG.width
let srcH = sourceCG.height
let side = min(srcW, srcH)
let cropRect = CGRect(x: (srcW - side) / 2, y: (srcH - side) / 2, width: side, height: side)
guard let squareCG = sourceCG.cropping(to: cropRect) else {
    fputs("Error: failed to crop source image\n", stderr)
    exit(1)
}

func renderIcon(pixelSize: Int, insetRatio: CGFloat, cornerRatio: CGFloat, withShadow: Bool) -> CGImage {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = size * insetRatio
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = rect.width * cornerRatio
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    if withShadow && pixelSize >= 64 {
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -size * 0.014),
            blur: size * 0.032,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        )
        ctx.addPath(path)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.draw(squareCG, in: rect)
    ctx.restoreGState()

    // Subtle crisp inner border
    ctx.saveGState()
    let borderWidth = max(1.0, size * 0.008)
    let strokeRect = rect.insetBy(dx: borderWidth / 2.0, dy: borderWidth / 2.0)
    let strokeRadius = max(0, radius - borderWidth / 2.0)
    let strokePath = CGPath(roundedRect: strokeRect, cornerWidth: strokeRadius, cornerHeight: strokeRadius, transform: nil)
    ctx.addPath(strokePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.setLineWidth(borderWidth)
    ctx.strokePath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

func savePNG(_ cgImage: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: cgImage)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try data.write(to: url, options: .atomic)
}

let fm = FileManager.default
let tempDir = fm.temporaryDirectory.appendingPathComponent("desktop-new-file-iconset-\(UUID().uuidString)", isDirectory: true)
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
defer { try? fm.removeItem(at: tempDir) }

try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

// Standard macOS AppIcon.iconset sizes (HIG squircle: ~82.4% body, ~22.37% corner radius)
let iconEntries: [(String, Int)] = [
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

for (filename, px) in iconEntries {
    let img = renderIcon(pixelSize: px, insetRatio: 0.088, cornerRatio: 0.2237, withShadow: true)
    try savePNG(img, to: iconsetDir.appendingPathComponent(filename))
}

let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fputs("Error: iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(1)
}

// Menu bar & Finder right-click icon (36x36 px = 18pt @2x, crisp rounded square)
let menuImg = renderIcon(pixelSize: 36, insetRatio: 0.04, cornerRatio: 0.28, withShadow: false)
try savePNG(menuImg, to: resourcesDir.appendingPathComponent("MenuIcon.png"))

// Settings window logo (256x256 px, clean rounded square)
let appLogoImg = renderIcon(pixelSize: 256, insetRatio: 0.04, cornerRatio: 0.2237, withShadow: false)
try savePNG(appLogoImg, to: resourcesDir.appendingPathComponent("AppLogo.png"))

print("Generated:")
print("  \(icnsURL.path)")
print("  \(resourcesDir.appendingPathComponent("MenuIcon.png").path)")
print("  \(resourcesDir.appendingPathComponent("AppLogo.png").path)")
