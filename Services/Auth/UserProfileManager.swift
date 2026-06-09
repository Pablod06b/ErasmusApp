import Foundation
import FirebaseFirestore
import FirebaseStorage
import UIKit

@MainActor
class UserProfileManager: ObservableObject {
    static let shared = UserProfileManager()
    private let db = Firestore.firestore()
    private let storage = Storage.storage()
    
    private init() {}
    
    func uploadProfileImage(_ image: UIImage, userId: String) async throws -> String {
        guard let data = image.jpegData(compressionQuality: 0.5) else {
            throw NSError(domain: "AppError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Error al procesar la imagen"])
        }
        
        let ref = storage.reference().child("profile_images/\(userId).jpg")
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        
        _ = try await ref.putDataAsync(data, metadata: metadata)
        
        var downloadURL: URL? = nil
        var lastError: Error? = nil
        
        for _ in 0..<3 {
            do {
                downloadURL = try await ref.downloadURL()
                break
            } catch {
                lastError = error
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        
        guard let finalURL = downloadURL else {
            throw lastError ?? NSError(domain: "AppError", code: -1, userInfo: [NSLocalizedDescriptionKey: "No se pudo obtener la URL final."])
        }
        
        let photoStringUrl = finalURL.absoluteString
        
        // Update user profile in Firestore
        try await db.collection("users").document(userId).updateData([
            "photoURL": photoStringUrl
        ])
        
        return photoStringUrl
    }
    
    func updateUserProfile(userId: String, updates: [String: Any]) async throws {
        try await db.collection("users").document(userId).updateData(updates)
    }

    // MARK: - Username

    /// Días que deben pasar entre cambios de username.
    static let usernameChangeCooldownDays = 30

    /// Valida el formato: 3-20 caracteres, solo letras, números, punto o guion bajo.
    static func isValidUsernameFormat(_ username: String) -> Bool {
        let pattern = "^[a-zA-Z0-9._]{3,20}$"
        return username.range(of: pattern, options: .regularExpression) != nil
    }

    /// Días restantes hasta poder volver a cambiar el username (0 si ya se puede).
    static func daysUntilNextChange(lastChangedAt: Date) -> Int {
        let elapsedDays = Calendar.current.dateComponents([.day], from: lastChangedAt, to: Date()).day ?? 0
        let remaining = usernameChangeCooldownDays - elapsedDays
        return max(0, remaining)
    }

    /// Comprueba si un username está libre (ignorando mayúsculas y al propio usuario).
    func isUsernameAvailable(_ username: String, currentUserId: String) async throws -> Bool {
        let normalized = username.lowercased().trimmingCharacters(in: .whitespaces)
        let snapshot = try await db.collection("users")
            .whereField("username", isEqualTo: normalized)
            .limit(to: 1)
            .getDocuments()
        // Disponible si no hay nadie o si el único resultado es el propio usuario
        return snapshot.documents.allSatisfy { $0.documentID == currentUserId }
    }

    /// Cambia el username comprobando cooldown y disponibilidad.
    func changeUsername(userId: String, oldUsername: String, newUsername: String) async throws {
        let normalized = newUsername.lowercased().trimmingCharacters(in: .whitespaces)

        guard Self.isValidUsernameFormat(normalized) else {
            throw NSError(domain: "AppError", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Formato de nombre de usuario no válido"])
        }

        // Cooldown según el perfil actual
        let userDoc = try await db.collection("users").document(userId).getDocument()
        if let lastChanged = (userDoc.data()?["usernameLastChangedAt"] as? Timestamp)?.dateValue() {
            let remaining = Self.daysUntilNextChange(lastChangedAt: lastChanged)
            if remaining > 0 {
                throw NSError(domain: "AppError", code: -1,
                              userInfo: [NSLocalizedDescriptionKey: "Podrás cambiar tu nombre de usuario en \(remaining) días"])
            }
        }

        // Disponibilidad
        let available = try await isUsernameAvailable(normalized, currentUserId: userId)
        guard available else {
            throw NSError(domain: "AppError", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Ese nombre de usuario ya está en uso"])
        }

        try await db.collection("users").document(userId).updateData([
            "username": normalized,
            "usernameLastChangedAt": Timestamp(date: Date())
        ])
    }
}
