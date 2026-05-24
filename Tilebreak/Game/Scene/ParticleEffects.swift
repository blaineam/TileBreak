import SpriteKit
import UIKit

/// Procedural particle emitters. Built at runtime so we don't ship .sks
/// files — keeps the bundle slim and themes can recolor on the fly.
@MainActor
enum ParticleEffects {

    /// Soft dust burst centered on a match. Short-lived, low cost.
    static func matchBurst(at point: CGPoint, tint: UIColor, comboLevel: Int) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = sparkTexture
        e.position = point
        e.particleBirthRate = 1200
        e.numParticlesToEmit = 18 + min(comboLevel, 8) * 4
        e.particleLifetime = 0.55
        e.particleLifetimeRange = 0.20
        e.particleSpeed = 110
        e.particleSpeedRange = 60
        e.emissionAngle = 0
        e.emissionAngleRange = .pi * 2
        e.particleAlpha = 0.95
        e.particleAlphaSpeed = -1.6
        e.particleScale = 0.18
        e.particleScaleRange = 0.10
        e.particleScaleSpeed = -0.2
        e.particleColor = tint
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.zPosition = 10_000
        // Auto-remove when done so we don't accumulate idle nodes.
        e.run(.sequence([.wait(forDuration: 1.0), .removeFromParent()]))
        return e
    }

    /// Score popup that tweens upward and fades. Re-used for combo callouts.
    static func scorePopup(_ amount: Int, at point: CGPoint, tint: UIColor,
                           comboLevel: Int = 1) -> SKLabelNode {
        let label = SKLabelNode(text: "+\(amount)")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = 22 + CGFloat(min(comboLevel, 6)) * 2
        label.fontColor = tint
        label.position = point
        label.alpha = 0
        label.zPosition = 10_001
        label.setScale(0.6)
        let appear = SKAction.group([
            .fadeAlpha(to: 1.0, duration: 0.10),
            .scale(to: 1.0, duration: 0.18)
        ])
        appear.timingMode = .easeOut
        let drift = SKAction.group([
            .moveBy(x: 0, y: 70, duration: 0.9),
            .fadeOut(withDuration: 0.9)
        ])
        drift.timingMode = .easeIn
        label.run(.sequence([appear, drift, .removeFromParent()]))
        return label
    }

    /// Wide screen flash + radial burst used on full-clear.
    static func winConfetti(in size: CGSize) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = sparkTexture
        e.position = CGPoint(x: size.width / 2, y: size.height + 20)
        e.particlePositionRange = CGVector(dx: size.width, dy: 0)
        e.particleBirthRate = 220
        e.numParticlesToEmit = 320
        e.particleLifetime = 2.8
        e.particleLifetimeRange = 1.4
        e.particleSpeed = 240
        e.particleSpeedRange = 120
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = .pi / 5
        e.yAcceleration = -160
        e.particleAlpha = 1.0
        e.particleAlphaSpeed = -0.30
        e.particleScale = 0.25
        e.particleScaleRange = 0.15
        e.particleColor = .white
        e.particleColorRedRange = 1.0
        e.particleColorGreenRange = 0.8
        e.particleColorBlueRange = 0.6
        e.particleColorBlendFactor = 1.0
        e.particleBlendMode = .add
        e.zPosition = 9_999
        return e
    }

    /// Pulsing glow ring suitable for highlighting hinted tiles.
    static func hintGlow(size tileSize: CGSize, tint: UIColor) -> SKNode {
        let radius = max(tileSize.width, tileSize.height) * 0.62
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.fillColor = .clear
        ring.strokeColor = tint
        ring.lineWidth = 4
        ring.glowWidth = 10
        ring.alpha = 0
        let pulse = SKAction.repeatForever(.sequence([
            .group([.fadeAlpha(to: 0.9, duration: 0.50), .scale(to: 1.08, duration: 0.50)]),
            .group([.fadeAlpha(to: 0.25, duration: 0.50), .scale(to: 0.95, duration: 0.50)])
        ]))
        ring.run(pulse)
        return ring
    }

    // MARK: - Shared procedural texture

    /// Single soft-disc sparkle texture, generated once and reused by all
    /// emitters. Cheaper than reading from disk and keeps the bundle small.
    static let sparkTexture: SKTexture = {
        let size = CGSize(width: 32, height: 32)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor.white.cgColor,
                UIColor.white.withAlphaComponent(0.6).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ]
            let space = CGColorSpaceCreateDeviceRGB()
            let gradient = CGGradient(colorsSpace: space,
                                      colors: colors as CFArray,
                                      locations: [0, 0.4, 1])!
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            cg.drawRadialGradient(gradient,
                                  startCenter: center, startRadius: 0,
                                  endCenter: center, endRadius: size.width / 2,
                                  options: [])
        }
        return SKTexture(image: img)
    }()
}
