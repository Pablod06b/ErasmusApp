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

    /// Clave normalizada que se usa como ID en la colección `usernames`.
    static func usernameKey(_ username: String) -> String {
        username.lowercased().trimmingCharacters(in: .whitespaces)
    }

    /// Reserva un username para un usuario (colección `usernames/{key}`).
    /// Se usa al registrarse. No comprueba colisiones de forma atómica (eso lo hace changeUsername).
    func reserveUsername(_ username: String, userId: String) async {
        let key = Self.usernameKey(username)
        guard !key.isEmpty else { return }
        try? await db.collection("usernames").document(key).setData(["uid": userId])
    }

    /// Comprueba si un username está libre consultando la colección de reservas.
    func isUsernameAvailable(_ username: String, currentUserId: String) async throws -> Bool {
        let key = Self.usernameKey(username)
        let doc = try await db.collection("usernames").document(key).getDocument()
        guard doc.exists else { return true }
        // Libre solo si la reserva es del propio usuario
        return (doc.data()?["uid"] as? String) == currentUserId
    }

    /// Cambia el username de forma atómica: comprueba cooldown, reserva el nuevo
    /// nombre (fallando si lo tiene otro) y libera el anterior.
    func changeUsername(userId: String, oldUsername: String, newUsername: String) async throws {
        let newKey = Self.usernameKey(newUsername)

        guard Self.isValidUsernameFormat(newKey) else {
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

        let oldKey = Self.usernameKey(oldUsername)
        let usernames = db.collection("usernames")
        let usersRef = db.collection("users").document(userId)

        // Transacción: reserva atómica del nuevo nombre + liberación del anterior + update del perfil
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let newDoc = try transaction.getDocument(usernames.document(newKey))
                if newDoc.exists, (newDoc.data()?["uid"] as? String) != userId {
                    errorPointer?.pointee = NSError(domain: "AppError", code: 409,
                        userInfo: [NSLocalizedDescriptionKey: "Ese nombre de usuario ya está en uso"])
                    return nil
                }
                transaction.setData(["uid": userId], forDocument: usernames.document(newKey))
                if oldKey != newKey, !oldKey.isEmpty {
                    transaction.deleteDocument(usernames.document(oldKey))
                }
                transaction.updateData([
                    "username": newKey,
                    "usernameLastChangedAt": Timestamp(date: Date())
                ], forDocument: usersRef)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }
}
