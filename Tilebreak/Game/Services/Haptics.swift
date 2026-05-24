import UIKit

/// Haptic feedback wrapper. Respects ``GameSettings.hapticsEnabled``.
/// Generators are pre-warmed on demand to reduce first-fire latency.
@MainActor
final class Haptics {
    static let shared = Haptics()

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let notification = UINotificationFeedbackGenerator()
    private let selection = UISelectionFeedbackGenerator()

    private init() {}

    private var enabled: Bool { GameSettings.shared.hapticsEnabled }

    func prepare() {
        guard enabled else { return }
        lightImpact.prepare()
        mediumImpact.prepare()
        rigidImpact.prepare()
        notification.prepare()
        selection.prepare()
    }

    func tileTap() {
        guard enabled else { return }
        selection.selectionChanged()
    }

    func match() {
        guard enabled else { return }
        mediumImpact.impactOccurred()
    }

    func invalid() {
        guard enabled else { return }
        rigidImpact.impactOccurred(intensity: 0.6)
    }

    func win() {
        guard enabled else { return }
        notification.notificationOccurred(.success)
    }

    func deadlock() {
        guard enabled else { return }
        notification.notificationOccurred(.warning)
    }
}
