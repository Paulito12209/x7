import SwiftUI
import SwiftData
import Contacts
import ContactsUI
import UIKit

/// Übernahme aus Apple-Kontakte.
/// - Import: über die System-Kontaktauswahl (CNContactPickerViewController). Dafür braucht die App
///   keine Kontaktfreigabe; der Nutzer sieht seine Kontakte, die App bekommt nur die ausgewählten.
/// - Abgleich: aktualisiert Foto und Geburtstag importierter Kontakte über `cnIdentifier`. Das geht nur
///   mit Freigabe (voll oder „eingeschränkt“ ab iOS 18) und wird nie ohne Nachfrage angestoßen.
/// Das Kontaktposter (iOS 17) ist für Apps nicht zugänglich, nur das Profilfoto (siehe PLAN-KONTAKTE.md).
/// Name, weitere Namen und das eigene Hintergrundbild werden beim Abgleich nie überschrieben.
enum ContactImport {
    static var keys: [CNKeyDescriptor] { [
        CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactOrganizationNameKey,
        CNContactBirthdayKey, CNContactImageDataKey, CNContactImageDataAvailableKey, CNContactThumbnailImageDataKey,
    ] as [CNKeyDescriptor] }

    // MARK: Import

    /// Zeigt die System-Kontaktauswahl (Mehrfachauswahl) und legt die gewählten Kontakte an.
    /// Bereits importierte (gleicher `cnIdentifier`) werden nur aktualisiert. Ergebnis: Anzahl neu angelegter.
    @MainActor
    static func pick(into context: ModelContext, completion: @escaping (Int) -> Void) {
        // Kurz warten: Wird aus einem Menü heraus aufgerufen, schließt sich das Menü erst noch
        // (sonst schlägt `present` stillschweigend fehl).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { present(into: context, completion: completion) }
    }

    @MainActor
    private static func present(into context: ModelContext, completion: @escaping (Int) -> Void) {
        guard let top = topViewController(), !top.isBeingDismissed else { return }
        let picker = CNContactPickerViewController()
        let delegate = PickerDelegate { picked in
            completion(insert(picked, into: context))
        }
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &PickerDelegate.key, delegate, .OBJC_ASSOCIATION_RETAIN)
        top.present(picker, animated: true)
    }

    @MainActor
    private static func insert(_ picked: [CNContact], into context: ModelContext) -> Int {
        let existing = (try? context.fetch(FetchDescriptor<Contact>())) ?? []
        var byID: [String: Contact] = [:]
        for c in existing { if let id = c.cnIdentifier { byID[id] = c } }
        // Mit Freigabe nochmals vollständig laden (dann sicher mit Foto in voller Größe).
        let full = refetch(picked.map(\.identifier))
        var added = 0
        for p in picked {
            let source = full[p.identifier] ?? p
            if let c = byID[source.identifier] {
                apply(source, to: c)
                continue
            }
            let name = displayName(source)
            guard !name.isEmpty else { continue }
            let c = Contact(name: name)
            c.cnIdentifier = source.identifier
            c.colorHex = Contact.palette[(existing.count + added) % Contact.palette.count]
            if source.isKeyAvailable(CNContactNicknameKey), !source.nickname.isEmpty { c.aliases = [source.nickname] }
            apply(source, to: c)
            context.insert(c)
            added += 1
        }
        return added
    }

    // MARK: Abgleich

    /// Hat die App eine Kontaktfreigabe (voll oder eingeschränkt)?
    static var canSync: Bool {
        let s = CNContactStore.authorizationStatus(for: .contacts)
        return s == .authorized || s == .limited
    }

    /// Fragt (einmalig, Systemdialog) nach der Freigabe und gleicht danach ab. Ergebnis: Anzahl aktualisierter.
    @MainActor
    static func requestAndSync(_ context: ModelContext) async -> Int? {
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        }
        guard canSync else { return nil }
        return sync(context)
    }

    /// Aktualisiert Foto und Geburtstag aller importierten Kontakte. Ohne Freigabe passiert nichts.
    @MainActor
    @discardableResult
    static func sync(_ context: ModelContext) -> Int {
        guard canSync else { return 0 }
        let linked = ((try? context.fetch(FetchDescriptor<Contact>())) ?? []).filter { $0.cnIdentifier != nil }
        guard !linked.isEmpty else { return 0 }
        let sources = refetch(linked.compactMap(\.cnIdentifier))
        var updated = 0
        for c in linked {
            guard let id = c.cnIdentifier, let s = sources[id] else { continue }
            let before = (c.photoData, c.birthday)
            apply(s, to: c)
            if before.0 != c.photoData || before.1 != c.birthday { updated += 1 }
        }
        return updated
    }

    // MARK: Intern

    /// Lädt Kontakte per Kennung aus dem Kontaktspeicher (nur mit Freigabe, sonst leer).
    private static func refetch(_ ids: [String]) -> [String: CNContact] {
        guard canSync, !ids.isEmpty else { return [:] }
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.predicate = CNContact.predicateForContacts(withIdentifiers: ids)
        var result: [String: CNContact] = [:]
        try? CNContactStore().enumerateContacts(with: request) { c, _ in result[c.identifier] = c }
        return result
    }

    /// Übernimmt Foto und Geburtstag (Name/Aliase/eigenes Hintergrundbild bleiben unangetastet).
    private static func apply(_ s: CNContact, to c: Contact) {
        if s.isKeyAvailable(CNContactImageDataKey), let data = s.imageData {
            c.photoData = downscaled(data)
        } else if s.isKeyAvailable(CNContactThumbnailImageDataKey), let data = s.thumbnailImageData {
            c.photoData = data
        }
        if s.isKeyAvailable(CNContactBirthdayKey), let b = s.birthday, let month = b.month, let day = b.day {
            var comps = DateComponents(year: b.year ?? 1604, month: month, day: day)
            comps.calendar = Calendar(identifier: .gregorian)
            if let date = comps.date {
                c.birthday = date
                c.birthdayHasYear = b.year != nil
            }
        }
    }

    private static func displayName(_ s: CNContact) -> String {
        let name = [s.givenName, s.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        if !name.isEmpty { return name }
        if s.isKeyAvailable(CNContactNicknameKey), !s.nickname.isEmpty { return s.nickname }
        return s.organizationName
    }

    /// Fotos auf max. 1200 px Kantenlänge verkleinern (Kartenhintergrund braucht nicht mehr).
    private static func downscaled(_ data: Data) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 1200
        let side = max(img.size.width, img.size.height)
        guard side > maxSide else { return img.jpegData(compressionQuality: 0.85) ?? data }
        let scale = maxSide / side
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let out = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: 0.85) ?? data
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var top = root
        while let next = top?.presentedViewController { top = next }
        return top
    }

    /// Delegate der Kontaktauswahl; hängt am Picker, damit er so lange lebt wie dieser.
    private final class PickerDelegate: NSObject, CNContactPickerDelegate {
        nonisolated(unsafe) static var key: UInt8 = 0
        let onPick: ([CNContact]) -> Void
        init(onPick: @escaping ([CNContact]) -> Void) { self.onPick = onPick }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            onPick(contacts)
        }
    }
}
