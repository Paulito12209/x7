import UIKit
import ImageIO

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

    /// Verkleinerte Fassung für Hintergründe von Karten und Zeilen (längste Kante höchstens `maxPixel`).
    /// Dekodiert direkt verkleinert (ImageIO), statt ein 12-MP-Foto voll zu laden: weniger Speicher, flüssiges Scrollen.
    static func thumbnail(_ data: Data?, maxPixel: Int = 1200) -> UIImage? {
        guard let data, !data.isEmpty else { return nil }
        let key = "\(key(for: data))@\(maxPixel)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let opts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithData(data as CFData, opts as CFDictionary) else { return image(data) }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else { return image(data) }
        let image = UIImage(cgImage: cg)
        cache.setObject(image, forKey: key, cost: cg.width * cg.height * 4)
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
