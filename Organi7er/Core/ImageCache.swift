import UIKit

/// Dekodierte Bilder aus gespeicherten `Data`. Ohne Cache dekodiert jeder Body-Neuaufbau (Kopfzeile, Menü, Listenzeilen)
/// das Foto erneut auf dem Hauptthread. Hier wird jedes Bild einmal dekodiert und für die Anzeige vorbereitet.
/// Schlüssel: Länge + Stichprobe über die ganzen Bytes (billig, auch bei großen Fotos; kein Volltext-Hash nötig).
enum ImageCache {
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 64 * 1024 * 1024 // ≈ 64 MB dekodierte Pixel; NSCache räumt bei Speicherdruck selbst auf
        return c
    }()

    static func image(_ data: Data?) -> UIImage? {
        guard let data, !data.isEmpty else { return nil }
        let key = key(for: data) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let raw = UIImage(data: data) else { return nil }
        let image = raw.preparingForDisplay() ?? raw
        let cost = Int(image.size.width * image.scale * image.size.height * image.scale * 4)
        cache.setObject(image, forKey: key, cost: cost)
        return image
    }

    private static func key(for data: Data) -> String {
        var h = Hasher()
        h.combine(data.count)
        data.withUnsafeBytes { buf in
            let n = buf.count
            let step = max(n / 512, 1)
            var i = 0
            while i < n { h.combine(buf[i]); i += step }
            h.combine(buf[n - 1])
        }
        return "\(data.count)-\(h.finalize())"
    }
}
