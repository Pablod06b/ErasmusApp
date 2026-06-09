import Foundation
import Combine
import FirebaseFirestore
import FirebaseAuth

class NotificationManager: ObservableObject {
    static let shared = NotificationManager()
    private let db = Firestore.firestore()
    private var listener: ListenerRegistration?

    @Published var notifications: [AppNotification] = []
    /// Toast activo — se limpia automáticamente a los 10 segundos.
    @Published var activeToast: AppNotification?

    private var toastTimer: Timer?
    /// IDs de notificaciones ya mostradas como toast en esta sesión.
    private var shownToastIds: Set<String> = []
    /// Fecha de inicio de sesión (para ignorar notificaciones viejas).
    private let sessionStart = Date()

    var unreadCount: Int {
        notifications.filter { !$0.isRead }.count
    }

    private init() {}

    deinit {
        listener?.remove()
    }

    func startListening() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        
        listener = db.collection("users").document(uid).collection("notifications")
            .order(by: "date", descending: true)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self, let documents = snapshot?.documents else { return }
                let updated = documents.compactMap { try? $0.data(as: AppNotification.self) }
                DispatchQueue.main.async {
                    self.notifications = updated
                    self.showToastForNewNotifications(updated)
                }
            }
    }

    private func showToastForNewNotifications(_ updated: [AppNotification]) {
        // Solo notificaciones sin leer, llegadas después de que abrimos sesión,
        // y que aún no hayamos mostrado como toast.
        guard let candidate = updated.first(where: { notif in
            guard !notif.isRead,
                  let id = notif.id, !shownToastIds.contains(id),
                  notif.date >= sessionStart
            else { return false }
            return true
        }) else { return }

        guard let id = candidate.id else { return }
        shownToastIds.insert(id)
        activeToast = candidate

        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in
            DispatchQueue.main.async { self?.activeToast = nil }
        }
    }

    func dismissToast() {
        toastTimer?.invalidate()
        activeToast = nil
    }
    
    func stopListening() {
        listener?.remove()
        listener = nil
    }
    
    func addNotification(type: NotificationType, title: String, message: String, relatedItemId: String? = nil, targetUserId: String) {
        let newNotification = AppNotification(
            id: nil,
            type: type,
            title: title,
            message: message,
            date: Date(),
            isRead: false,
            relatedItemId: relatedItemId
        )
        
        do {
            try db.collection("users").document(targetUserId).collection("notifications").addDocument(from: newNotification)
        } catch {
            print("Error sending notification: \(error)")
        }
    }
    
    func markAsRead(notificationId: String) {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        db.collection("users").document(uid).collection("notifications").document(notificationId).updateData([
            "isRead": true
        ])
    }
    
    func markAllAsRead() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let batch = db.batch()

        for notif in notifications where !notif.isRead {
            if let id = notif.id {
                let ref = db.collection("users").document(uid).collection("notifications").document(id)
                batch.updateData(["isRead": true], forDocument: ref)
            }
        }

        batch.commit()
    }

    func deleteNotification(notificationId: String) {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        db.collection("users").document(uid).collection("notifications").document(notificationId).delete()
        notifications.removeAll { $0.id == notificationId }
    }
}
