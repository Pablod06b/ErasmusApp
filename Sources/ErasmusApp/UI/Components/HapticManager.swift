// HapticManager.swift
#if canImport(UIKit)
import UIKit

final class HapticManager {
    static let shared = HapticManager()
    private init() {}

    // MARK: - Impact
    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    // MARK: - Notification
    func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }

    // MARK: - Semantic helpers
    func like()        { impact(.medium) }
    func save()        { impact(.light) }
    func success()     { notification(.success) }
    func error()       { notification(.error) }
    func selection()   { UISelectionFeedbackGenerator().selectionChanged() }
    func heavy()       { impact(.heavy) }
    func soft()        { impact(.soft) }
}
#endif
