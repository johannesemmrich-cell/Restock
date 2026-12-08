// Issue #294 (A7): der eine Weg „Artikel in einen anderen Laden“ für Auftrag move_item und die zwei Wege der Schnell-Eingabe, mit lastModified.
import Foundation

extension ShoppingItem {
    /// Verschiebt den Artikel in `store`: Kategorie wie `adoptCategory(of:from:)`, Zuweisung bleibt nur, wenn `store` geteilt
    /// ist und das Mitglied kennt (wie die Bearbeiten-Ansicht), `lastModified`. Gibt den bisherigen Laden zurück.
    @discardableResult
    func move(to store: Store, now: Date = Date()) -> Store? {
        let old = self.store
        store.adoptCategory(of: self, from: old)
        self.store = store
        if store.shareID == nil || !store.members.contains(assignedTo) { assignedTo = "" }
        lastModified = now
        return old
    }
}
