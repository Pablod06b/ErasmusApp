import Foundation
import FirebaseFirestore
import FirebaseStorage
import FirebaseAuth
#if canImport(UIKit)
import UIKit
#endif

/// Gestiona el listado de pisos (colección `housingListings` en Firestore).
@MainActor
class HousingManager: ObservableObject {
    static let shared = HousingManager()
    private let db = Firestore.firestore()
    private let storage = Storage.storage()

    @Published var listings: [HousingListing] = []
    @Published var isLoading = false

    private init() {}

    // MARK: - Fetch
    func fetchListings(city: String? = nil, maxPrice: Double? = nil) async {
        isLoading = true
        do {
            var query: Query = db.collection("housingListings")
            if let city = city, !city.isEmpty {
                query = query.whereField("city", isEqualTo: city)
            }
            let snapshot = try await query.limit(to: 50).getDocuments()

            var fetched = snapshot.documents.compactMap { try? $0.data(as: HousingListing.self) }
            if let maxPrice = maxPrice {
                fetched = fetched.filter { $0.price <= maxPrice }
            }
            fetched.sort { $0.createdAt > $1.createdAt }
            listings = fetched
            isLoading = false
        } catch {
            print("Error fetching housing listings: \(error)")
            listings = []
            isLoading = false
        }
    }

    // MARK: - Create
    @discardableResult
    func createListing(_ listing: HousingListing) async -> Bool {
        do {
            try db.collection("housingListings").document(listing.id).setData(from: listing)
            await fetchListings(city: listing.city)
            return true
        } catch {
            print("Error creating housing listing: \(error)")
            return false
        }
    }

    func deleteListing(_ id: String) async {
        try? await db.collection("housingListings").document(id).delete()
        listings.removeAll { $0.id == id }
    }

    // MARK: - Images
    #if canImport(UIKit)
    func uploadImages(_ images: [UIImage], listingId: String) async -> [String] {
        guard let uid = Auth.auth().currentUser?.uid else { return [] }
        var urls: [String] = []
        for (index, image) in images.enumerated() {
            guard let data = image.jpegData(compressionQuality: 0.6) else { continue }
            let ref = storage.reference().child("housing/\(uid)/\(listingId)_\(index).jpg")
            let meta = StorageMetadata()
            meta.contentType = "image/jpeg"
            do {
                _ = try await ref.putDataAsync(data, metadata: meta)
                let url = try await ref.downloadURL().absoluteString
                urls.append(url)
            } catch {
                print("Error uploading housing image: \(error)")
            }
        }
        return urls
    }
    #endif
}
