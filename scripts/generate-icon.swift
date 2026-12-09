#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let tempDir = FileManager.default.temporaryDirectory
    .appendingPathComponent("stopwatch3d-icon-\(UUID().uuidString)", isDirectory: true)
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)

try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

func drawIcon(size: CGFloat) -> CGImage? {
    let pixelSize = Int(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: pixelSize * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        return nil
    }

    ctx.scaleBy(x: size / 1024.0, y: size / 1024.0)

    // macOS rounded icon squircle
    let insetRect = CGRect(x: 84, y: 84, width: 856, height: 856)
    let squircle = CGPath(roundedRect: insetRect, cornerWidth: 196, cornerHeight: 196, transform: nil)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Sky-to-sea gradient backdrop
    let skyColors = [
        CGColor(red: 0.04, green: 0.34, blue: 0.80, alpha: 1.0),
        CGColor(red: 0.12, green: 0.65, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.45, green: 0.90, blue: 0.98, alpha: 1.0)
    ] as CFArray
    if let skyGrad = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            skyGrad,
            start: CGPoint(x: 512, y: 940),
            end: CGPoint(x: 512, y: 360),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // Back wave band
    ctx.setFillColor(CGColor(red: 0.05, green: 0.46, blue: 0.88, alpha: 1.0))
    let backWave = CGMutablePath()
    backWave.move(to: CGPoint(x: 60, y: 80))
    backWave.addLine(to: CGPoint(x: 60, y: 420))
    backWave.addCurve(
        to: CGPoint(x: 540, y: 465),
        control1: CGPoint(x: 220, y: 495),
        control2: CGPoint(x: 380, y: 390)
    )
    backWave.addCurve(
        to: CGPoint(x: 964, y: 425),
        control1: CGPoint(x: 700, y: 540),
        control2: CGPoint(x: 850, y: 460)
    )
    backWave.addLine(to: CGPoint(x: 964, y: 80))
    backWave.closeSubpath()
    ctx.addPath(backWave)
    ctx.fillPath()

    // Wind Waker turquoise foam band
    ctx.setFillColor(CGColor(red: 0.25, green: 0.88, blue: 0.95, alpha: 1.0))
    let midWave = CGMutablePath()
    midWave.move(to: CGPoint(x: 60, y: 80))
    midWave.addLine(to: CGPoint(x: 60, y: 315))
    midWave.addCurve(
        to: CGPoint(x: 530, y: 340),
        control1: CGPoint(x: 210, y: 245),
        control2: CGPoint(x: 370, y: 410)
    )
    midWave.addCurve(
        to: CGPoint(x: 964, y: 330),
        control1: CGPoint(x: 690, y: 270),
        control2: CGPoint(x: 840, y: 395)
    )
    midWave.addLine(to: CGPoint(x: 964, y: 80))
    midWave.closeSubpath()
    ctx.addPath(midWave)
    ctx.fillPath()

    // Deep cobalt foreground wave
    ctx.setFillColor(CGColor(red: 0.025, green: 0.24, blue: 0.64, alpha: 1.0))
    let frontWave = CGMutablePath()
    frontWave.move(to: CGPoint(x: 60, y: 80))
    frontWave.addLine(to: CGPoint(x: 60, y: 278))
    frontWave.addCurve(
        to: CGPoint(x: 530, y: 304),
        control1: CGPoint(x: 210, y: 208),
        control2: CGPoint(x: 370, y: 374)
    )
    frontWave.addCurve(
        to: CGPoint(x: 964, y: 294),
        control1: CGPoint(x: 690, y: 234),
        control2: CGPoint(x: 840, y: 358)
    )
    frontWave.addLine(to: CGPoint(x: 964, y: 80))
    frontWave.closeSubpath()
    ctx.addPath(frontWave)
    ctx.fillPath()

    // Crisp cartoon whitecap line
    ctx.setStrokeColor(CGColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 0.95))
    ctx.setLineWidth(14)
    ctx.setLineCap(.round)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: 60, y: 292))
    ctx.addCurve(
        to: CGPoint(x: 530, y: 318),
        control1: CGPoint(x: 210, y: 222),
        control2: CGPoint(x: 370, y: 388)
    )
    ctx.addCurve(
        to: CGPoint(x: 964, y: 308),
        control1: CGPoint(x: 690, y: 248),
        control2: CGPoint(x: 840, y: 372)
    )
    ctx.strokePath()

    // Minimalist glowing stopwatch emblem centered above waves
    let dialCenter = CGPoint(x: 512, y: 550)
    let dialRadius: CGFloat = 200

    // Top crown button
    ctx.setFillColor(CGColor(red: 0.96, green: 0.99, blue: 1.0, alpha: 0.95))
    ctx.fill(CGRect(x: 472, y: 766, width: 80, height: 34))
    ctx.fill(CGRect(x: 494, y: 742, width: 36, height: 32))

    // Side reset/lap nub
    ctx.saveGState()
    ctx.translateBy(x: 660, y: 698)
    ctx.rotate(by: -.pi / 4)
    ctx.fill(CGRect(x: -18, y: -24, width: 36, height: 48))
    ctx.restoreGState()

    // Dial body
    ctx.setFillColor(CGColor(red: 0.03, green: 0.12, blue: 0.25, alpha: 0.88))
    ctx.fillEllipse(in: CGRect(
        x: dialCenter.x - dialRadius,
        y: dialCenter.y - dialRadius,
        width: dialRadius * 2,
        height: dialRadius * 2
    ))

    // Outer white ring
    ctx.setStrokeColor(CGColor(red: 0.97, green: 0.99, blue: 1.0, alpha: 0.96))
    ctx.setLineWidth(26)
    ctx.strokeEllipse(in: CGRect(
        x: dialCenter.x - dialRadius,
        y: dialCenter.y - dialRadius,
        width: dialRadius * 2,
        height: dialRadius * 2
    ))

    // Pomodoro turquoise-to-gold arc
    ctx.setStrokeColor(CGColor(red: 0.36, green: 0.94, blue: 0.96, alpha: 1.0))
    ctx.setLineWidth(18)
    ctx.setLineCap(.round)
    ctx.beginPath()
    ctx.addArc(
        center: dialCenter,
        radius: 148,
        startAngle: .pi / 2,
        endAngle: -.pi / 3,
        clockwise: true
    )
    ctx.strokePath()

    // Crisp gold stopwatch hand
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.86, blue: 0.40, alpha: 1.0))
    ctx.setLineWidth(20)
    ctx.beginPath()
    ctx.move(to: dialCenter)
    ctx.addLine(to: CGPoint(x: dialCenter.x + 88, y: dialCenter.y + 76))
    ctx.strokePath()

    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: dialCenter.x - 18, y: dialCenter.y - 18, width: 36, height: 36))

    ctx.restoreGState()

    // Subtle glass rim around squircle
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.32))
    ctx.setLineWidth(8)
    ctx.addPath(squircle)
    ctx.strokePath()

    return ctx.makeImage()
}

let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, name) in sizes {
    guard let image = drawIcon(size: CGFloat(px)) else {
        fputs("Failed to render icon at \(px)px\n", stderr)
        exit(1)
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode PNG for \(name)\n", stderr)
        exit(1)
    }
    try pngData.write(to: iconsetDir.appendingPathComponent(name))
}

try FileManager.default.createDirectory(
    at: outputICNS.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", outputICNS.path]
try process.run()
process.waitUntilExit()
if process.terminationStatus != 0 {
    fputs("iconutil exited with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
