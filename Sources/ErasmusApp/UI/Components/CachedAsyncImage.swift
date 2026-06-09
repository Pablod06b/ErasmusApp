import SwiftUI
#if canImport(UIKit)
import UIKit

/// Drop-in replacement de `AsyncImage` con caché en memoria + disco.
/// Soporta las dos APIs habituales:
///
/// ```
/// CachedAsyncImage(url: url) { phase in ... }
/// CachedAsyncImage(url: url) { img in img.resizable() } placeholder: { ... }
/// ```
struct CachedAsyncImage: View {
    private let url: URL?
    private let transaction: Transaction
    private let builder: (AsyncImagePhase) -> AnyView

    @State private var phase: AsyncImagePhase = .empty
    @State private var loadedURL: URL?

    init<C: View>(
        url: URL?,
        scale: CGFloat = 1.0,
        transaction: Transaction = Transaction(animation: .default),
        @ViewBuilder content: @escaping (AsyncImagePhase) -> C
    ) {
        self.url = url
        self.transaction = transaction
        self.builder = { AnyView(content($0)) }
    }

    init<I: View, P: View>(
        url: URL?,
        scale: CGFloat = 1.0,
        transaction: Transaction = Transaction(animation: .default),
        @ViewBuilder content: @escaping (Image) -> I,
        @ViewBuilder placeholder: @escaping () -> P
    ) {
        self.url = url
        self.transaction = transaction
        self.builder = { phase in
            switch phase {
            case .success(let img): return AnyView(content(img))
            default: return AnyView(placeholder())
            }
        }
    }

    var body: some View {
        builder(phase)
            .task(id: url) { await load() }
    }

    private func load() async {
        guard let url else {
            phase = .empty
            return
        }
        if loadedURL == url, case .success = phase { return }

        if let cached = ImageCache.shared.cachedImage(for: url) {
            let img = Image(uiImage: cached)
            withTransaction(transaction) {
                phase = .success(img)
                loadedURL = url
            }
            return
        }

        phase = .empty
        let result = await ImageCache.shared.image(for: url)
        guard !Task.isCancelled else { return }
        if let ui = result {
            let img = Image(uiImage: ui)
            withTransaction(transaction) {
                phase = .success(img)
                loadedURL = url
            }
        } else {
            withTransaction(transaction) {
                phase = .failure(URLError(.cannotLoadFromNetwork))
                loadedURL = url
            }
        }
    }
}
#endif
