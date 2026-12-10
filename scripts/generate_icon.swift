#!/usr/bin/env swift
// Generuje ikonę Orbit: czarne tło, fioletowa kula w środku i orbita z czterema księżycami (cztery aplikacje).
// Użycie: swift scripts/generate_icon.swift Orbit/Resources/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func render(size: Int) -> CGImage {
    let s = CGFloat(size)
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Zaokrąglony kwadrat (siatka macOS: 824/1024 z marginesem).
    let inset = s * 0.098
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let shape = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.225, cornerHeight: rect.width * 0.225, transform: nil)
    ctx.addPath(shape)
    ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(0x14101F), color(0x000000)] as CFArray, locations: [0, 1])!,
                           start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
    let center = CGPoint(x: s / 2, y: s / 2)

    // Orbita (elipsa nachylona).
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: -0.42)
    let orbit = CGRect(x: -rect.width * 0.40, y: -rect.width * 0.17, width: rect.width * 0.80, height: rect.width * 0.34)
    ctx.setStrokeColor(color(0xB79CFF, 0.55))
    ctx.setLineWidth(s * 0.012)
    ctx.strokeEllipse(in: orbit)

    // Kula z poświatą.
    ctx.setShadow(offset: .zero, blur: s * 0.08, color: color(0x8B5CF6, 0.9))
    let r = rect.width * 0.17
    ctx.addEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
    ctx.clip()
    ctx.drawRadialGradient(CGGradient(colorsSpace: space, colors: [color(0xE9DDFF), color(0xB79CFF), color(0x6A3CF0)] as CFArray,
                                      locations: [0, 0.45, 1])!,
                           startCenter: CGPoint(x: -r * 0.35, y: r * 0.35), startRadius: 0, endCenter: .zero, endRadius: r, options: [])
    ctx.restoreGState()

    // Cztery księżyce na orbicie (z przodu — rysowane na wierzchu).
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: -0.42)
    let moons: [(CGFloat, UInt32)] = [(0.2, 0x7CC4FF), (1.75, 0xFF9CE0), (3.4, 0x6BFFD1), (4.8, 0xFFB36B)]
    for (angle, hex) in moons {
        let p = CGPoint(x: cos(angle) * orbit.width / 2, y: sin(angle) * orbit.height / 2)
        let m = s * 0.035
        ctx.setShadow(offset: .zero, blur: s * 0.03, color: color(hex, 0.9))
        ctx.setFillColor(color(hex))
        ctx.fillEllipse(in: CGRect(x: p.x - m, y: p.y - m, width: m * 2, height: m * 2))
    }
    ctx.restoreGState()
    return ctx.makeImage()!
}

let sizes: [(String, Int)] = [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                              ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)]
for (name, size) in sizes {
    let url = output.appending(path: "icon_\(name).png")
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, render(size: size), nil)
    CGImageDestinationFinalize(destination)
}
print("Zapisano ikony w \(output.path)")
