// ExploreView.swift
import SwiftUI
import PhotosUI

// MARK: - Main Explore View
struct ExploreView: View {
    @StateObject private var socialManager = SocialManager.shared
    @StateObject private var favoritesManager = FavoritesManager.shared
    @EnvironmentObject var authManager: FirebaseAuthManager

    @State private var searchText = ""
    @State private var selectedSection: ExploreSection = .cities
    @State private var selectedDestinationFilter: String = ""
    @State private var selectedInterestFilter: String = ""
    @State private var selectedEventCategory: String = "Todos"
    @State private var discoveredUsers: [UserProfile] = []
    @State private var isLoadingUsers = false
    @State private var showDestinationExplorer = false

    @StateObject private var housingManager = HousingManager.shared
    @State private var housingMaxPrice: Double? = nil
    @State private var contactConversation: Conversation? = nil
    @State private var showCreateHousing = false

    enum ExploreSection: String, CaseIterable {
        case cities = "Ciudades"
        case people = "Personas"
        case events = "Eventos"
        case housing = "Pisos"

        var icon: String {
            switch self {
            case .cities: return "globe.europe.africa"
            case .people: return "person.2.fill"
            case .events: return "sparkles"
            case .housing: return "house.fill"
            }
        }
    }

    let eventCategories = ["Todos", "Fiesta", "Cultural", "Deporte", "Gratis", "Hoy", "Popular"]
    let interests = ["Fiesta", "Viajes", "Tecnología", "Cultura", "Gastronomía", "Deporte", "Arte", "Música", "Fotografía", "Naturaleza"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Search Bar
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 8)

                // Section Picker
                sectionPicker
                    .padding(.bottom, 8)

                // Content
                ScrollView {
                    VStack(spacing: 20) {
                        switch selectedSection {
                        case .cities:
                            citiesSection
                        case .people:
                            peopleSection
                        case .events:
                            eventsSection
                        case .housing:
                            housingSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("Explorar")
            .navigationBarTitleDisplayMode(.large)
            .sheet(isPresented: $showDestinationExplorer) {
                DestinationExplorerView()
            }
            .sheet(item: $contactConversation) { conv in
                NavigationStack {
                    ChatDetailView(conversation: conv)
                        .environmentObject(authManager)
                }
            }
            .sheet(isPresented: $showCreateHousing) {
                CreateHousingView(defaultCity: housingCity) {
                    Task { await loadHousing() }
                }
                .environmentObject(authManager)
            }
            .task {
                await loadUsers()
            }
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("Buscar personas, eventos, ciudades...", text: $searchText)
                .font(.subheadline)
                .submitLabel(.search)
                .onSubmit { Task { await loadUsers() } }
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.15), lineWidth: 1))
    }

    // MARK: - Section Picker

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(ExploreSection.allCases, id: \.self) { section in
                    Button(action: {
                        withAnimation(.spring(response: 0.3)) { selectedSection = section }
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: section.icon)
                                .font(.caption)
                            Text(section.rawValue)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            selectedSection == section ?
                            AnyShapeStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)) :
                            AnyShapeStyle(Color(UIColor.secondarySystemGroupedBackground))
                        )
                        .foregroundColor(selectedSection == section ? .white : .primary)
                        .cornerRadius(20)
                        .shadow(color: selectedSection == section ? .blue.opacity(0.25) : .clear, radius: 6, x: 0, y: 3)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Cities Section

    private var citiesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Banner CTA for destination exploration
            Button(action: { showDestinationExplorer = true }) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 50, height: 50)
                        Image(systemName: "globe.europe.africa.fill")
                            .font(.title2)
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Explorar destinos Erasmus")
                            .font(.headline)
                            .foregroundColor(.primary)
                        Text("Descubre ciudades con estadísticas detalladas")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.04), radius: 8, x: 0, y: 3)
            }
            .buttonStyle(PlainButtonStyle())

            // Cities grid
            SectionHeaderExplore(title: "Ciudades populares", icon: "flame.fill", color: .orange)

            let filtered = searchText.isEmpty ? CityInfo.sampleCities :
                CityInfo.sampleCities.filter {
                    $0.name.localizedCaseInsensitiveContains(searchText) ||
                    $0.country.localizedCaseInsensitiveContains(searchText)
                }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(filtered) { city in
                    NavigationLink(destination: CityGuideView(city: city)) {
                        CityCardView(city: city)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    // MARK: - People Section

    private var peopleSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Filters
            VStack(alignment: .leading, spacing: 10) {
                Text("Filtrar personas")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(label: "Todos", isSelected: selectedInterestFilter.isEmpty) {
                            selectedInterestFilter = ""
                            Task { await loadUsers() }
                        }
                        ForEach(interests, id: \.self) { interest in
                            FilterChip(label: interest, isSelected: selectedInterestFilter == interest) {
                                selectedInterestFilter = selectedInterestFilter == interest ? "" : interest
                                Task { await loadUsers() }
                            }
                        }
                    }
                }
            }

            if isLoadingUsers {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else if discoveredUsers.isEmpty {
                EmptyStateView(
                    icon: "person.2.slash",
                    title: "No se encontraron personas",
                    message: "Prueba con otros filtros o destinos."
                )
            } else {
                SectionHeaderExplore(title: "\(discoveredUsers.count) erasmus encontrados", icon: "person.2.fill", color: .blue)

                LazyVStack(spacing: 12) {
                    ForEach(discoveredUsers) { user in
                        NavigationLink(destination: UserProfileView(userToDisplay: user.toExtendedUserProfile())) {
                            UserDiscoveryCard(user: user)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: - Events Section

    private var eventsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Category filters
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(eventCategories, id: \.self) { cat in
                        FilterChip(label: cat, isSelected: selectedEventCategory == cat) {
                            selectedEventCategory = cat
                        }
                    }
                }
            }

            SectionHeaderExplore(title: "Eventos destacados", icon: "sparkles", color: .purple)

            // Real events from Firestore
            if EventManager.shared.events.isEmpty {
                exploreEmptyState(
                    icon: "calendar.badge.exclamationmark",
                    title: "Aún no hay eventos",
                    message: "Sé el primero en crear un evento en tu ciudad."
                )
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(EventManager.shared.events) { event in
                        EventCardView(evento: event)
                    }
                }
            }
        }
    }

    // MARK: - Housing Section

    private var housingCity: String {
        selectedDestinationFilter.isEmpty ? (authManager.currentUser?.destination ?? "") : selectedDestinationFilter
    }

    private var housingSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeaderExplore(title: "Pisos disponibles", icon: "house.fill", color: .green)
                Spacer()
                Button {
                    showCreateHousing = true
                } label: {
                    Label("Publicar", systemImage: "plus.circle.fill")
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundColor(.green)
                }
            }

            // Filtro de precio máximo
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(label: "Cualquier precio", isSelected: housingMaxPrice == nil) {
                        housingMaxPrice = nil
                        Task { await loadHousing() }
                    }
                    ForEach([300.0, 400.0, 500.0, 700.0], id: \.self) { price in
                        FilterChip(label: "≤ \(Int(price))€", isSelected: housingMaxPrice == price) {
                            housingMaxPrice = price
                            Task { await loadHousing() }
                        }
                    }
                }
            }

            if housingManager.isLoading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            } else if housingManager.listings.isEmpty {
                exploreEmptyState(
                    icon: "house",
                    title: "Sin pisos todavía",
                    message: "Aún no hay pisos publicados\(housingCity.isEmpty ? "" : " en \(housingCity)"). ¡Sé el primero pulsando «Publicar»!"
                )
            } else {
                LazyVStack(spacing: 14) {
                    ForEach(housingManager.listings) { listing in
                        HousingCardView(listing: listing, onContact: { contactOwner(of: listing) })
                    }
                }
            }
        }
        .task(id: housingCity) { await loadHousing() }
    }

    private func loadHousing() async {
        await housingManager.fetchListings(
            city: housingCity.isEmpty ? nil : housingCity,
            maxPrice: housingMaxPrice
        )
    }

    private func contactOwner(of listing: HousingListing) {
        guard let myId = authManager.currentUser?.id, myId != listing.userId else { return }
        Task {
            guard let convId = await ChatManager.shared.getOrCreateConversation(with: listing.userId) else { return }
            await MainActor.run {
                contactConversation = Conversation(
                    id: convId,
                    participants: [myId, listing.userId],
                    lastMessage: "",
                    lastMessageTime: Date(),
                    otherUser: ChatUser(id: listing.userId, name: listing.ownerName,
                                        avatarUrl: listing.ownerPhotoURL, university: nil)
                )
            }
        }
    }

    private func exploreEmptyState(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundColor(.gray.opacity(0.5))
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(14)
    }

    // MARK: - Data Loaders

    private func loadUsers() async {
        isLoadingUsers = true
        let destination = selectedDestinationFilter.isEmpty ? nil : selectedDestinationFilter
        let interests = selectedInterestFilter.isEmpty ? [] : [selectedInterestFilter]

        let query = searchText.isEmpty ? "" : searchText
        let results = await socialManager.fetchUsers(destination: destination, interests: interests)

        discoveredUsers = query.isEmpty ? results : results.filter {
            $0.displayName.localizedCaseInsensitiveContains(query) ||
            $0.username.localizedCaseInsensitiveContains(query) ||
            $0.destination.localizedCaseInsensitiveContains(query) ||
            $0.university.localizedCaseInsensitiveContains(query)
        }
        isLoadingUsers = false
    }

}

// MARK: - City Card View

struct CityCardView: View {
    let city: CityInfo
    @StateObject private var favoritesManager = FavoritesManager.shared

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Background
            Group {
                if city.coverImageName != "default_image",
                   let _ = UIImage(named: city.coverImageName) {
                    Image(city.coverImageName)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: gradientColors(for: city.id),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .frame(height: 160)
            .clipped()

            // Gradient overlay
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.65)],
                startPoint: .center,
                endPoint: .bottom
            )

            // City info
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(city.countryFlag)
                        .font(.title2)
                    Spacer()
                    Button(action: {
                        Task { await favoritesManager.toggleCity(city) }
                    }) {
                        Image(systemName: favoritesManager.isCitySaved(city.name) ? "bookmark.fill" : "bookmark")
                            .font(.subheadline)
                            .foregroundColor(.white)
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                Text(city.name)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                Text(city.country)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.85))

                HStack(spacing: 4) {
                    Text(city.costOfLiving.icon)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.25))
                        .cornerRadius(6)

                    Text("🎉 \(city.partyScene)/5")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.25))
                        .cornerRadius(6)
                }
            }
            .padding(10)
        }
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
        .clipped()
    }

    func gradientColors(for id: String) -> [Color] {
        let gradients: [[Color]] = [
            [.blue, .purple],
            [.orange, .red],
            [.green, .teal],
            [.pink, .purple],
            [.indigo, .blue],
            [.teal, .green],
            [.red, .orange],
            [.purple, .pink]
        ]
        let index = ((id.hashValue % gradients.count) + gradients.count) % gradients.count
        return gradients[index]
    }
}

// MARK: - City Detail View

struct CityDetailView: View {
    let city: CityInfo
    @StateObject private var favoritesManager = FavoritesManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Hero
                ZStack(alignment: .bottomLeading) {
                    Group {
                        if city.coverImageName != "default_image",
                           let _ = UIImage(named: city.coverImageName) {
                            Image(city.coverImageName)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(
                                colors: CityCardView(city: city).gradientColors(for: city.id),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                    }
                    .frame(height: 260)
                    .clipped()

                    LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(city.countryFlag) \(city.name)")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        Text(city.country)
                            .font(.headline)
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .padding(20)
                }

                VStack(alignment: .leading, spacing: 24) {
                    // Description
                    Text(city.description)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .lineSpacing(4)
                        .padding(.top, 8)

                    // Quick Stats
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Estadísticas")
                            .font(.headline)
                            .fontWeight(.bold)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            CityStatCard(icon: "eurosign.circle.fill", label: "Coste de vida", value: city.costOfLiving.icon, color: .green)
                            CityStatCard(icon: "shield.fill", label: "Seguridad", value: "\(city.safetyScore)/5", color: .blue)
                            CityStatCard(icon: "music.note", label: "Vida nocturna", value: "\(city.partyScene)/5 🎉", color: .purple)
                            CityStatCard(icon: "building.columns.fill", label: "Cultura", value: "\(city.cultureScore)/5 🏛️", color: .orange)
                        }
                    }

                    // Info Row
                    VStack(alignment: .leading, spacing: 10) {
                        InfoRow(icon: "thermometer.medium", label: "Clima", value: city.climateDescription)
                        InfoRow(icon: "textformat.abc", label: "Idioma", value: city.language)
                        InfoRow(icon: "house.fill", label: "Alquiler medio", value: city.averageRent)
                        InfoRow(icon: "person.3.fill", label: "Estudiantes", value: "\(city.studentPopulation.formatted()) estudiantes")
                    }

                    // Universities
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Universidades")
                            .font(.headline)
                            .fontWeight(.bold)
                        ForEach(city.universities, id: \.self) { uni in
                            HStack(spacing: 8) {
                                Image(systemName: "graduationcap.fill")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                Text(uni)
                                    .font(.subheadline)
                            }
                        }
                    }

                    // Attractions
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Qué ver")
                            .font(.headline)
                            .fontWeight(.bold)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(city.topAttractions, id: \.self) { attraction in
                                    Text(attraction)
                                        .font(.caption)
                                        .fontWeight(.medium)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.blue.opacity(0.1))
                                        .foregroundColor(.blue)
                                        .cornerRadius(10)
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 40)
            }
        }
        .ignoresSafeArea(edges: .top)
        .navigationBarBackButtonHidden(false)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { Task { await favoritesManager.toggleCity(city) } }) {
                    Image(systemName: favoritesManager.isCitySaved(city.name) ? "bookmark.fill" : "bookmark")
                        .foregroundColor(favoritesManager.isCitySaved(city.name) ? .blue : .primary)
                }
            }
        }
    }
}

// MARK: - User Discovery Card

struct UserDiscoveryCard: View {
    let user: UserProfile

    var body: some View {
        HStack(spacing: 14) {
            // Avatar
            Group {
                if !user.photoURL.isEmpty, let url = URL(string: user.photoURL) {
                    CachedAsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let img): img.resizable().scaledToFill()
                        case .failure: initialsAvatar(user.displayName)
                        default: Color.gray.opacity(0.2)
                        }
                    }
                } else {
                    initialsAvatar(user.displayName)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.1), radius: 4)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(user.displayName)
                        .font(.headline)
                    Spacer()
                    Text(user.destination.isEmpty ? "Sin destino" : user.destination)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.blue.opacity(0.12))
                        .foregroundColor(.blue)
                        .cornerRadius(8)
                }
                Text("@\(user.username)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !user.university.isEmpty {
                    Text(user.university)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !user.interests.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(user.interests.prefix(3), id: \.self) { interest in
                                Text(interest)
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.1))
                                    .foregroundColor(.purple)
                                    .cornerRadius(6)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

@ViewBuilder
private func initialsAvatar(_ name: String) -> some View {
    let initials = name.split(separator: " ").prefix(2).compactMap { $0.first }.map { String($0) }.joined()
    let seed = ((name.hashValue % 6) + 6) % 6
    let colors: [Color] = [.blue, .purple, .teal, .orange, .pink, .indigo]
    ZStack {
        colors[seed].opacity(0.8)
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)
    }
}

// MARK: - Housing Card View

struct HousingCardView: View {
    let listing: HousingListing
    var onContact: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                // Foto del piso (o placeholder)
                if let first = listing.photoURLs.first, let url = URL(string: first) {
                    CachedAsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.15))
                    }
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 80, height: 80)
                        .overlay(
                            Image(systemName: "house.fill")
                                .font(.title)
                                .foregroundColor(.white)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(listing.title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(listing.address)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack(spacing: 8) {
                        Label("\(listing.price, format: .number.precision(.fractionLength(0)))€/mes", systemImage: "eurosign.circle.fill")
                            .font(.subheadline)
                            .fontWeight(.bold)
                            .foregroundColor(.green)
                        Spacer()
                        Text("\(listing.roomsAvailable) hab. libre")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            // Amenities
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(listing.amenities, id: \.self) { amenity in
                        Text(amenity)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.1))
                            .foregroundColor(.green)
                            .cornerRadius(8)
                    }
                }
            }

            // Contact
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 28, height: 28)
                        .overlay(Image(systemName: "person.fill").font(.caption2).foregroundColor(.gray))
                    Text(listing.ownerName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(action: onContact) {
                    Text("Contactar")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.blue)
                        .cornerRadius(10)
                }
            }
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

// MARK: - Helper Subviews

struct SectionHeaderExplore: View {
    let title: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundColor(color).font(.subheadline)
            Text(title).font(.headline).fontWeight(.bold)
            Spacer()
        }
    }
}

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .fontWeight(.semibold)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    isSelected ?
                    AnyShapeStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)) :
                    AnyShapeStyle(Color(UIColor.secondarySystemGroupedBackground))
                )
                .foregroundColor(isSelected ? .white : .primary)
                .cornerRadius(20)
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.gray.opacity(isSelected ? 0 : 0.2), lineWidth: 1))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct CityStatCard: View {
    let icon: String
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon).foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.headline)
                .fontWeight(.bold)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .background(color.opacity(0.08))
        .cornerRadius(12)
    }
}

struct InfoRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundColor(.blue)
                .frame(width: 24)
            Text(label)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Create Housing Listing

struct CreateHousingView: View {
    let defaultCity: String
    var onCreated: () -> Void = {}

    @EnvironmentObject var authManager: FirebaseAuthManager
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var address = ""
    @State private var city = ""
    @State private var price = ""
    @State private var rooms = "1"
    @State private var totalRooms = "1"
    @State private var description = ""
    @State private var amenitiesText = ""
    @State private var contactInfo = ""
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var isValid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty &&
        !city.trimmingCharacters(in: .whitespaces).isEmpty &&
        (Double(price) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Información básica") {
                    TextField("Título (ej. Habitación en piso compartido)", text: $title)
                    TextField("Ciudad", text: $city)
                    TextField("Dirección", text: $address)
                    TextField("Precio €/mes", text: $price)
                        .keyboardType(.numberPad)
                }

                Section("Habitaciones") {
                    TextField("Habitaciones disponibles", text: $rooms)
                        .keyboardType(.numberPad)
                    TextField("Habitaciones totales", text: $totalRooms)
                        .keyboardType(.numberPad)
                }

                Section("Detalles") {
                    TextField("Descripción", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                    TextField("Comodidades (separadas por comas)", text: $amenitiesText)
                    TextField("Contacto (WhatsApp, email…)", text: $contactInfo)
                }

                Section("Fotos") {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 5, matching: .images) {
                        Label("Añadir fotos (\(selectedImages.count))", systemImage: "photo.on.rectangle")
                    }
                    if !selectedImages.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Array(selectedImages.enumerated()), id: \.offset) { _, img in
                                    Image(uiImage: img).resizable().scaledToFill()
                                        .frame(width: 64, height: 64)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }

                if let errorMessage = errorMessage {
                    Text(errorMessage).foregroundColor(.red).font(.caption)
                }
            }
            .navigationTitle("Publicar piso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Button("Publicar") { Task { await submit() } }
                            .disabled(!isValid)
                    }
                }
            }
            .onAppear { if city.isEmpty { city = defaultCity } }
            .onChange(of: photoItems) { items in
                Task {
                    var imgs: [UIImage] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            imgs.append(img)
                        }
                    }
                    await MainActor.run { selectedImages = imgs }
                }
            }
        }
    }

    private func submit() async {
        guard let user = authManager.currentUser else { return }
        isSubmitting = true
        errorMessage = nil

        let listingId = UUID().uuidString
        var photoURLs: [String] = []
        if !selectedImages.isEmpty {
            photoURLs = await HousingManager.shared.uploadImages(selectedImages, listingId: listingId)
        }

        let amenities = amenitiesText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let listing = HousingListing(
            id: listingId,
            userId: user.id,
            ownerName: user.displayName,
            ownerPhotoURL: user.photoURL.isEmpty ? nil : user.photoURL,
            city: city.trimmingCharacters(in: .whitespaces),
            title: title.trimmingCharacters(in: .whitespaces),
            description: description,
            price: Double(price) ?? 0,
            roomsAvailable: Int(rooms) ?? 1,
            totalRooms: Int(totalRooms) ?? 1,
            amenities: amenities,
            photoURLs: photoURLs,
            address: address,
            availableFrom: Date(),
            contactInfo: contactInfo,
            flatmateInterests: [],
            flatmateSchedule: "",
            createdAt: Date()
        )

        let ok = await HousingManager.shared.createListing(listing)
        isSubmitting = false
        if ok {
            onCreated()
            dismiss()
        } else {
            errorMessage = "No se pudo publicar el piso. Inténtalo de nuevo."
        }
    }
}
