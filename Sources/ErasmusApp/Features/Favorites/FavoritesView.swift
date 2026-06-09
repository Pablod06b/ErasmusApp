// FavoritesView.swift
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

struct FavoritesView: View {
    @StateObject private var favoritesManager = FavoritesManager.shared
    @EnvironmentObject var authManager: FirebaseAuthManager

    @State private var selectedTab: FavoritesTab = .todos
    @State private var navPath: [FavoritesRoute] = []

    enum FavoritesTab: String, CaseIterable {
        case todos = "Todos"
        case publicaciones = "Posts"
        case ciudades = "Ciudades"
        case personas = "Personas"

        var icon: String {
            switch self {
            case .todos: return "bookmark.fill"
            case .publicaciones: return "doc.text.fill"
            case .ciudades: return "globe.europe.africa.fill"
            case .personas: return "person.2.fill"
            }
        }
    }

    /// IDs sencillos para ser Hashable sin importar el modelo completo.
    enum FavoritesRoute: Hashable {
        case post(String)   // postId
        case event(String)  // eventId / firestoreId
        case user(String)   // userId
        case city(String)   // cityName
    }

    var filteredItems: [SavedItem] {
        switch selectedTab {
        case .todos:        return favoritesManager.savedItems
        case .publicaciones: return favoritesManager.savedItems.filter { $0.type == .post || $0.type == .event }
        case .ciudades:     return favoritesManager.savedItems.filter { $0.type == .city }
        case .personas:     return favoritesManager.savedItems.filter { $0.type == .user }
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            VStack(spacing: 0) {
                tabSelector
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                if filteredItems.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredItems) { item in
                                FavoriteItemRow(item: item, onTap: { push(item) })
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .padding(.bottom, 80)
                    }
                }
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("Guardados")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: FavoritesRoute.self) { route in
                routeDestination(route)
            }
            .onAppear {
                if let userId = authManager.currentUser?.id {
                    favoritesManager.loadFavorites(for: userId)
                }
            }
        }
    }

    // MARK: - Navigation push
    private func push(_ item: SavedItem) {
        switch item.type {
        case .post:   navPath.append(.post(item.itemId))
        case .event:  navPath.append(.event(item.itemId))
        case .user:   navPath.append(.user(item.itemId))
        case .city:   navPath.append(.city(item.itemId))
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: FavoritesRoute) -> some View {
        switch route {
        case .post(let id):
            SavedPostLoader(postId: id).environmentObject(authManager)
        case .event(let id):
            SavedEventLoader(eventId: id).environmentObject(authManager)
        case .user(let id):
            SavedUserProfileLoader(userId: id).environmentObject(authManager)
        case .city(let name):
            if let city = AvailableCities.all.first(where: { $0.name == name }) {
                CityComingSoonView(city: city)
            } else {
                ContentUnavailableView("Ciudad no encontrada", systemImage: "globe.slash")
            }
        }
    }

    // MARK: - Tab Selector

    private var tabSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FavoritesTab.allCases, id: \.self) { tab in
                    Button(action: {
                        withAnimation(.spring(response: 0.3)) { selectedTab = tab }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: tab.icon).font(.caption)
                            Text(tab.rawValue).font(.subheadline).fontWeight(.semibold)
                            if tab != .todos {
                                let count = favoritesManager.savedItems.filter {
                                    switch tab {
                                    case .publicaciones: return $0.type == .post || $0.type == .event
                                    case .ciudades: return $0.type == .city
                                    case .personas: return $0.type == .user
                                    default: return false
                                    }
                                }.count
                                if count > 0 {
                                    Text("\(count)")
                                        .font(.caption2)
                                        .fontWeight(.bold)
                                        .foregroundColor(selectedTab == tab ? .white.opacity(0.9) : .secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(selectedTab == tab ? Color.white.opacity(0.25) : Color.gray.opacity(0.2))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            selectedTab == tab ?
                            AnyShapeStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)) :
                            AnyShapeStyle(Color(UIColor.secondarySystemGroupedBackground))
                        )
                        .foregroundColor(selectedTab == tab ? .white : .primary)
                        .cornerRadius(20)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bookmark.slash")
                .font(.system(size: 60))
                .foregroundColor(.gray.opacity(0.4))
            Text("Nada guardado aún")
                .font(.title2)
                .fontWeight(.bold)
            Text(emptyStateMessage)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
    }

    private var emptyStateMessage: String {
        switch selectedTab {
        case .todos: return "Guarda publicaciones, ciudades y personas para encontrarlas fácilmente."
        case .publicaciones: return "Guarda publicaciones o eventos tocando el icono de marcador."
        case .ciudades: return "Guarda ciudades Erasmus para compararlas más tarde."
        case .personas: return "Guarda perfiles de otros erasmus que te interesen."
        }
    }
}

// MARK: - Favorite Item Row

struct FavoriteItemRow: View {
    let item: SavedItem
    let onTap: () -> Void
    @StateObject private var favoritesManager = FavoritesManager.shared
    @State private var isOpening = false

    var body: some View {
        Button(action: {
            isOpening = true
            onTap()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { isOpening = false }
        }) {
            HStack(spacing: 14) {
                typeIcon

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.headline)
                        .lineLimit(1)
                    if let subtitle = item.subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        typeLabel
                        Spacer()
                        Text(item.savedAt.formatted(.relative(presentation: .named)))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                if isOpening {
                    ProgressView().scaleEffect(0.8)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(14)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(16)
            .shadow(color: .black.opacity(0.03), radius: 5, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { await removeItem() }
            } label: {
                Label("Eliminar", systemImage: "bookmark.slash")
            }
        }
    }

    @ViewBuilder
    private var typeIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(iconBackground)
                .frame(width: 50, height: 50)
            Image(systemName: iconName)
                .font(.title2)
                .foregroundColor(iconColor)
        }
    }

    private var typeLabel: some View {
        Text(typeLabelText)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(iconBackground)
            .foregroundColor(iconColor)
            .cornerRadius(6)
    }

    private var iconName: String {
        switch item.type {
        case .post: return "doc.text.fill"
        case .event: return "calendar.badge.plus"
        case .city: return "globe.europe.africa.fill"
        case .user: return "person.fill"
        }
    }

    private var iconColor: Color {
        switch item.type {
        case .post: return .blue
        case .event: return .purple
        case .city: return .orange
        case .user: return .green
        }
    }

    private var iconBackground: Color {
        iconColor.opacity(0.12)
    }

    private var typeLabelText: String {
        switch item.type {
        case .post: return "Publicación"
        case .event: return "Evento"
        case .city: return "Ciudad"
        case .user: return "Persona"
        }
    }

    private func removeItem() async {
        guard let userId = Auth.auth().currentUser?.uid else { return }
        switch item.type {
        case .post:
            if let post = await PostManager.shared.fetchPost(id: item.itemId) {
                await favoritesManager.togglePost(post)
            }
        case .event:
            let stub = Evento(title: item.title, location: "", date: "",
                              category: "", firestoreId: item.itemId)
            await favoritesManager.toggleEvent(stub)
        case .city:
            if let city = CityInfo.sampleCities.first(where: { $0.name == item.itemId }) {
                await favoritesManager.toggleCity(city)
            }
        case .user:
            // removeFavorite directly
            _ = userId
            let db = Firestore.firestore()
            if let snap = try? await db.collection("users").document(userId)
                .collection("favorites")
                .whereField("itemId", isEqualTo: item.itemId)
                .whereField("type", isEqualTo: "user")
                .getDocuments() {
                for doc in snap.documents { try? await doc.reference.delete() }
            }
        }
    }
}

// MARK: - Lazy loaders for Guardados navigation

struct SavedPostLoader: View {
    let postId: String
    @EnvironmentObject var authManager: FirebaseAuthManager
    @State private var post: ErasmusPost?
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Cargando publicación…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let post {
                PostDetailView(post: post).environmentObject(authManager)
            } else {
                ContentUnavailableView("Publicación no disponible", systemImage: "doc.slash")
            }
        }
        .task {
            post = await PostManager.shared.fetchPost(id: postId)
            isLoading = false
        }
    }
}

struct SavedEventLoader: View {
    let eventId: String
    @EnvironmentObject var authManager: FirebaseAuthManager
    @State private var evento: Evento?
    @State private var isLoading = true
    private let db = Firestore.firestore()

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Cargando evento…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let evento {
                EventDetailView(evento: evento).environmentObject(authManager)
            } else {
                ContentUnavailableView("Evento no disponible", systemImage: "calendar.badge.exclamationmark")
            }
        }
        .task {
            if let doc = try? await db.collection("events").document(eventId).getDocument(),
               doc.exists {
                var e = try? doc.data(as: Evento.self)
                e?.firestoreId = doc.documentID
                evento = e
            }
            isLoading = false
        }
    }
}

struct SavedUserProfileLoader: View {
    let userId: String
    @EnvironmentObject var authManager: FirebaseAuthManager
    @State private var profile: ExtendedUserProfile?
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Cargando perfil…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let profile {
                UserProfileView(userToDisplay: profile).environmentObject(authManager)
            } else {
                ContentUnavailableView("Perfil no disponible", systemImage: "person.slash")
            }
        }
        .task {
            let db = Firestore.firestore()
            if let snap = try? await db.collection("users").document(userId).getDocument(),
               let p = try? snap.data(as: UserProfile.self) {
                profile = p.toExtendedUserProfile()
            }
            isLoading = false
        }
    }
}
