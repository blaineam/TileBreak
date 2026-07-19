#!/usr/bin/env swift
//
// Generates the 512×512 Game Center artwork App Store Connect requires for
// every leaderboard and achievement before the Game Center configuration can
// be submitted.
//
// Style matches the three hand-made leaderboard images committed in 133380c:
// a cream mahjong tile on the warm "Lantern" gradient, with a flat glyph on
// the tile face. Colours below are sampled from those originals so new art
// sits alongside the old without a visible seam.
//
// Achievement glyphs are the achievement's OWN `systemImage` from
// AchievementCatalog, so the Game Center art and the in-app achievement list
// show the same symbol. That mapping is duplicated here rather than imported
// because this is a standalone script, not part of the app target — the test
// `test_artworkGlyphsCoverEveryAchievement` keeps the two in step.
//
// Usage:  swift Tools/generate_gamecenter_art.swift [outputDir]
// Default outputDir: AppStore/gamecenter-images
//
// Idempotent: skips any file that already exists, so the three originals are
// never overwritten. Delete a file to regenerate it.

import AppKit
import Foundation

// MARK: - Palette (sampled from the original artwork)

let gradientTop = NSColor(red: 38 / 255.0, green: 23 / 255.0, blue: 8 / 255.0, alpha: 1)
let gradientBottom = NSColor(red: 145 / 255.0, green: 94 / 255.0, blue: 23 / 255.0, alpha: 1)
let tileCream = NSColor(red: 244 / 255.0, green: 236 / 255.0, blue: 217 / 255.0, alpha: 1)
let tileEdge = NSColor(red: 196 / 255.0, green: 186 / 255.0, blue: 163 / 255.0, alpha: 1)
let glyphGreen = NSColor(red: 21 / 255.0, green: 105 / 255.0, blue: 80 / 255.0, alpha: 1)
let glyphRed = NSColor(red: 192 / 255.0, green: 57 / 255.0, blue: 43 / 255.0, alpha: 1)

// MARK: - What to draw

/// (filename stem, SF Symbol, glyph colour)
struct Art {
    let id: String
    let symbol: String
    let color: NSColor
}

// Achievements — glyph mirrors AchievementCatalog's `systemImage`.
let achievements: [Art] = [
    Art(id: "tilebreak.achievement.first_clear",          symbol: "sparkles",                    color: glyphRed),
    Art(id: "tilebreak.achievement.ten_clears",           symbol: "square.stack.3d.up.fill",     color: glyphGreen),
    Art(id: "tilebreak.achievement.fifty_clears",         symbol: "crown.fill",                  color: glyphRed),
    Art(id: "tilebreak.achievement.arcade_sprint",        symbol: "hare.fill",                   color: glyphGreen),
    Art(id: "tilebreak.achievement.arcade_blitz",         symbol: "bolt.fill",                   color: glyphRed),
    Art(id: "tilebreak.achievement.classic_speedrun",     symbol: "stopwatch.fill",              color: glyphGreen),
    Art(id: "tilebreak.achievement.flawless",             symbol: "diamond.fill",                color: glyphRed),
    Art(id: "tilebreak.achievement.no_undo_classic",      symbol: "arrow.uturn.backward.circle", color: glyphGreen),
    Art(id: "tilebreak.achievement.tool_free_streak",     symbol: "leaf.fill",                   color: glyphGreen),
    Art(id: "tilebreak.achievement.combo_8",              symbol: "flame.fill",                  color: glyphRed),
    Art(id: "tilebreak.achievement.combo_12",             symbol: "flame.circle.fill",           color: glyphRed),
    Art(id: "tilebreak.achievement.every_arcade_layout",  symbol: "map.fill",                    color: glyphGreen),
    Art(id: "tilebreak.achievement.every_classic_layout", symbol: "globe.asia.australia.fill",   color: glyphGreen),
    Art(id: "tilebreak.achievement.both_modes",           symbol: "arrow.triangle.2.circlepath", color: glyphRed),
    Art(id: "tilebreak.achievement.score_25k",            symbol: "chart.line.uptrend.xyaxis",   color: glyphGreen),
    Art(id: "tilebreak.achievement.arcade_score_15k",     symbol: "star.circle.fill",            color: glyphRed),
    Art(id: "tilebreak.achievement.three_day_streak",     symbol: "calendar",                    color: glyphGreen),
    Art(id: "tilebreak.achievement.seven_day_streak",     symbol: "calendar.badge.checkmark",    color: glyphRed),
    Art(id: "tilebreak.achievement.comeback_clear",       symbol: "shuffle",                     color: glyphGreen),
]

// Arcade leaderboards — one per (layout, metric). The metric picks the glyph
// (star = score, stopwatch = time) and the layout name is set below the tile,
// so the eight boards are distinguishable at a glance in the Game Center list.
let arcadeLayouts = ["blossom": "Blossom", "lantern": "Lantern", "bridge": "Bridge", "kite": "Kite"]
var leaderboards: [(art: Art, caption: String)] = []
for (slug, display) in arcadeLayouts.sorted(by: { $0.key < $1.key }) {
    leaderboards.append((Art(id: "tilebreak.arcade.\(slug).best_score",
                             symbol: "star.fill", color: glyphRed), display))
    leaderboards.append((Art(id: "tilebreak.arcade.\(slug).best_time",
                             symbol: "stopwatch.fill", color: glyphGreen), display))
}

// MARK: - Drawing

let size = CGFloat(512)

func render(_ art: Art, caption: String?) -> Data? {
    // Draw into an explicit 512×512 opaque bitmap rather than
    // NSImage.lockFocus(). lockFocus() renders at the *display's* scale, so
    // on a Retina Mac it silently produces a 1024×1024 RGBA PNG — which ASC
    // rejects twice over: wrong dimensions, and Game Center art may not
    // carry an alpha channel.
    // Drawn WITH alpha — CoreGraphics will not back a bitmap context with a
    // 24-bit no-alpha rep — then flattened to opaque RGB on the way out.
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: size, height: size)

    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.restoreGraphicsState() }
    let ctx = context.cgContext

    // Background gradient, dark top-left → warm bottom-right.
    let gradient = NSGradient(starting: gradientTop, ending: gradientBottom)!
    gradient.draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -55)

    // Tile body. Slightly taller than wide, like a mahjong tile.
    let tileRect = NSRect(x: size * 0.19, y: size * 0.13,
                          width: size * 0.62, height: size * 0.74)
    let tile = NSBezierPath(roundedRect: tileRect, xRadius: size * 0.075, yRadius: size * 0.075)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26,
                  color: NSColor.black.withAlphaComponent(0.45).cgColor)
    tileEdge.setFill()
    tile.fill()
    ctx.restoreGState()

    // Face inset a hair off the bottom edge so the tile reads as 3-D.
    let faceRect = tileRect.insetBy(dx: 0, dy: 0).offsetBy(dx: 0, dy: size * 0.014)
    let face = NSBezierPath(roundedRect: faceRect, xRadius: size * 0.075, yRadius: size * 0.075)
    tileCream.setFill()
    face.fill()

    // Glyph, centred on the tile face (nudged up when a caption is present).
    let glyphBox = faceRect.width * 0.62
    let config = NSImage.SymbolConfiguration(pointSize: glyphBox, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: art.symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let tinted = NSImage(size: symbol.size)
        tinted.lockFocus()
        art.color.set()
        NSRect(origin: .zero, size: symbol.size).fill(using: .sourceOver)
        symbol.draw(at: .zero, from: NSRect(origin: .zero, size: symbol.size),
                    operation: .destinationIn, fraction: 1)
        tinted.unlockFocus()

        let yNudge: CGFloat = caption == nil ? 0 : faceRect.height * 0.07
        let drawRect = NSRect(
            x: faceRect.midX - tinted.size.width / 2,
            y: faceRect.midY - tinted.size.height / 2 + yNudge,
            width: tinted.size.width, height: tinted.size.height
        )
        tinted.draw(in: drawRect)
    } else {
        FileHandle.standardError.write("  ! unknown SF Symbol: \(art.symbol)\n".data(using: .utf8)!)
    }

    // Caption (arcade layout name) on the lower part of the tile face.
    if let caption {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * 0.072, weight: .heavy),
            .foregroundColor: glyphGreen.withAlphaComponent(0.85),
            .paragraphStyle: style,
        ]
        let text = caption as NSString
        let h = text.size(withAttributes: attrs).height
        text.draw(in: NSRect(x: faceRect.minX, y: faceRect.minY + faceRect.height * 0.09,
                             width: faceRect.width, height: h),
                  withAttributes: attrs)
    }

    // Flatten to an opaque RGB PNG. The gradient already covers every pixel,
    // so nothing is lost — but the alpha CHANNEL itself must go, since ASC
    // rejects Game Center art that carries one.
    NSGraphicsContext.current = nil
    guard let drawn = rep.cgImage,
          let opaque = CGContext(
              data: nil, width: Int(size), height: Int(size),
              bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          )
    else { return nil }
    opaque.draw(drawn, in: CGRect(x: 0, y: 0, width: size, height: size))
    guard let flattened = opaque.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: flattened).representation(using: .png, properties: [:])
}

// MARK: - Main

let args = CommandLine.arguments
let outDir = args.count > 1
    ? args[1]
    : FileManager.default.currentDirectoryPath + "/AppStore/gamecenter-images"

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

var written = 0, skipped = 0, failed = 0
var jobs: [(Art, String?)] = achievements.map { ($0, nil) }
jobs += leaderboards.map { ($0.art, $0.caption) }

for (art, caption) in jobs {
    let path = "\(outDir)/\(art.id).png"
    if FileManager.default.fileExists(atPath: path) {
        print("· \(art.id).png (exists)")
        skipped += 1
        continue
    }
    guard let data = render(art, caption: caption) else {
        print("! \(art.id).png (render failed)")
        failed += 1
        continue
    }
    do {
        try data.write(to: URL(fileURLWithPath: path))
        print("✓ \(art.id).png")
        written += 1
    } catch {
        print("! \(art.id).png (\(error))")
        failed += 1
    }
}

print("\n\(written) written, \(skipped) skipped, \(failed) failed → \(outDir)")
if failed > 0 { exit(1) }
