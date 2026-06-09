// CityRequestManager.swift — peticiones de usuarios para activar nuevas ciudades
import Foundation
import FirebaseFirestore
import FirebaseAuth

/// Gestiona las peticiones de los usuarios para que se active una ciudad.
/// Documento: `cityRequests/{cityName}` con:
///   - count: número total de peticiones (denormalizado)
///   - userIds: array de UIDs que quieren ser notificados al activar
///
/// Si el usuario aún no está autenticado (onboarding), las ciudades se guardan
/// en UserDefaults y se envían a Firestore al completar el registro.
@MainActor
final class CityRequestManager: ObservableObject {
    static let shared = CityRequestManager()

    @Published var requestedCities: Set<String> = []
    @Published var counts: [String: Int] = [:]

    private let db = Firestore.firestore()
    private let pendingKey = "pendingCityRequests"

    private var pendingCities: [String] {
        get { UserDefaults.standard.stringArray(forKey: pendingKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: pendingKey) }
    }

    private init() {}

    /// El usuario actual se apunta para recibir notificación cuando se active la ciudad.
    /// Si aún no está autenticado, guarda la petición en UserDefaults y la sincroniza
    /// tras el registro (ver `flushPending()`).
    @discardableResult
    func subscribe(toCity cityName: String) async -> Bool {
        guard let uid = Auth.auth().currentUser?.uid else {
            // Sin sesión: guardar pendiente para después del registro
            if !pendingCities.contains(cityName) {
                pendingCities.append(cityName)
            }
            requestedCities.insert(cityName)
            AppErrorManager.shared.success("Te avisaremos cuando termines de registrarte 🎉", icon: "bell.badge.fill")
            return true
        }
        return await sendSubscription(cityName: cityName, uid: uid)
    }

    private func sendSubscription(cityName: String, uid: String) async -> Bool {
        let ref = db.collection("cityRequests").document(cityName)
        do {
            try await ref.setData([
                "userIds": FieldValue.arrayUnion([uid]),
                "count": FieldValue.increment(Int64(1)),
                "lastRequestedAt": FieldValue.serverTimestamp(),
                "cityName": cityName
            ], merge: true)
            requestedCities.insert(cityName)
            counts[cityName, default: 0] += 1
            AppErrorManager.shared.success("Te avisaremos cuando llegue a \(cityName) 🎉", icon: "bell.badge.fill")
            return true
        } catch {
            print("CityRequest error: \(error)")
            AppErrorManager.shared.report("No se pudo registrar tu petición. Inténtalo de nuevo.")
            return false
        }
    }

    /// Llamar justo después de completar el registro/login para enviar
    /// a Firestore las ciudades que el usuario guardó antes de autenticarse.
    func flushPending() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let pending = pendingCities
        guard !pending.isEmpty else { return }
        for city in pending {
            _ = await sendSubscription(cityName: city, uid: uid)
        }
        pendingCities = []
    }

    /// El usuario se desapunta de las notificaciones de esa ciudad.
    @discardableResult
    func unsubscribe(fromCity cityName: String) async -> Bool {
        guard let uid = Auth.auth().currentUser?.uid else { return false }
        let ref = db.collection("cityRequests").document(cityName)
        do {
            try await ref.setData([
                "userIds": FieldValue.arrayRemove([uid]),
                "count": FieldValue.increment(Int64(-1))
            ], merge: true)
            requestedCities.remove(cityName)
            counts[cityName] = max(0, (counts[cityName] ?? 1) - 1)
            return true
        } catch {
            print("CityRequest unsubscribe error: \(error)")
            return false
        }
    }

    /// Devuelve true si el usuario actual ya pidió esta ciudad
    func hasRequested(_ cityName: String) -> Bool {
        requestedCities.contains(cityName)
    }

    /// Carga el estado actual al iniciar sesión: ¿qué ciudades pidió ya el usuario?
    func loadUserSubscriptions() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        do {
            let snap = try await db.collection("cityRequests").getDocuments()
            var subscribed = Set<String>()
            var newCounts: [String: Int] = [:]
            for doc in snap.documents {
                if let uids = doc.data()["userIds"] as? [String], uids.contains(uid) {
                    subscribed.insert(doc.documentID)
                }
                if let c = doc.data()["count"] as? Int {
                    newCounts[doc.documentID] = c
                }
            }
            requestedCities = subscribed
            counts = newCounts
        } catch {
            print("CityRequest load error: \(error)")
        }
    }
}
