import Foundation
#if canImport(UIKit)
import UIKit

/// Caché en memoria + disco para imágenes remotas. La capa de disco se apoya
/// en `URLCache.shared` (configurada en `Erasmus_AppApp.init`) y la de
/// memoria en un `NSCache` propio para evitar decodificaciones repetidas.
final class ImageCache {
    static let shared = ImageCache()

    private let memory = NSCache<NSURL, UIImage>()
    private let session: URLSession
    private var inflight: [URL: Task<UIImage?, Never>] = [:]
    private let inflightLock = NSLock()

    private init() {
        memory.countLimit = 300
        memory.totalCostLimit = 80 * 1024 * 1024 // ~80MB en RAM

        let config = URLSessionConfiguration.default
        config.urlCache = URLCache.shared
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: config)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
    }

    @objc private func handleMemoryWarning() {
        memory.removeAllObjects()
    }

    func cachedImage(for url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    /// Carga la imagen desde memoria, disco o red. Coalesce peticiones en vuelo
    /// para que múltiples vistas pidiendo la misma URL solo descarguen una vez.
    func image(for url: URL) async -> UIImage? {
        if let img = memory.object(forKey: url as NSURL) { return img }

        inflightLock.lock()
        if let existing = inflight[url] {
            inflightLock.unlock()
            return await existing.value
        }
        let task = Task<UIImage?, Never> { [weak self] in
            guard let self else { return nil }
            defer {
                self.inflightLock.lock()
                self.inflight[url] = nil
                self.inflightLock.unlock()
            }
            do {
                let req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
                let (data, _) = try await self.session.data(for: req)
                guard let image = UIImage(data: data) else { return nil }
                let cost = data.count
                self.memory.setObject(image, forKey: url as NSURL, cost: cost)
                return image
            } catch {
                return nil
            }
        }
        inflight[url] = task
        inflightLock.unlock()
        return await task.value
    }

    /// Pre-descarga imágenes en segundo plano. Se ignoran URLs ya cacheadas.
    func prefetch(_ urls: [URL]) {
        for url in urls {
            if memory.object(forKey: url as NSURL) != nil { continue }
            Task.detached(priority: .utility) { [weak self] in
                _ = await self?.image(for: url)
            }
        }
    }

    func clearMemory() {
        memory.removeAllObjects()
    }
}
#endif
