import Foundation

public extension Player {
    /// Normalises a name for searching: case, accents, and the Latin letters that accent folding
    /// leaves alone.
    ///
    /// `ı` is the one that matters most here. It is not a dotted `i` with something removed — it
    /// is its own letter, so `diacriticInsensitive` will not touch it and a search for "yildiz"
    /// misses Kenan Yıldız forever. The same is true of `ø`, `ł`, `đ` and `ß`, which are letters
    /// rather than decorated vowels. Hangul passes through untouched, so a Korean query is
    /// compared exactly as typed.
    static func searchFold(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s.folding(options: [.caseInsensitive, .widthInsensitive],
                            locale: Locale(identifier: "en_US_POSIX")) {
            if let replacement = standaloneLetters[ch] {
                out += replacement
            } else {
                out.append(ch)
            }
        }
        return out.folding(options: [.diacriticInsensitive],
                           locale: Locale(identifier: "en_US_POSIX"))
    }

    private static let standaloneLetters: [Character: String] = [
        "ı": "i", "ø": "o", "ł": "l", "đ": "d", "ß": "ss", "æ": "ae", "œ": "oe",
        "þ": "th", "ð": "d", "ħ": "h", "ŋ": "n", "ĸ": "k",
    ]

    /// Everything this player could reasonably be called, folded for comparison.
    ///
    /// All of the name fields, not just the display name. A save that has been through the Korean
    /// naming tool keeps Latin in `first`/`last` and Korean in `commonName`, so searching one
    /// field only works in exactly one of the two scripts. And FM does not always split names —
    /// Kenan Yıldız arrives as first `"Kenan Yıldız"` with an empty surname — so the joined form
    /// has to be searchable too.
    var searchKeys: [String] {
        var keys = [firstName, lastName, fullName]
        if let c = commonName { keys.append(c) }
        return keys.filter { !$0.isEmpty }.map(Player.searchFold)
    }

    /// Whether the player answers to this name, in either script.
    func matchesName(_ query: String) -> Bool {
        let q = Player.searchFold(query).trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return false }
        return searchKeys.contains { $0.contains(q) }
    }
}

public extension Snapshot {
    /// Players answering to a name, best first.
    ///
    /// Deliberately a list. Namesakes are common enough to have burned this project already —
    /// there are two Conceições and two Perins in the database, and picking "the" match by name
    /// silently reported the wrong player's ability. Anything acting on the result should
    /// disambiguate by ``Player/id``, which is FM's own unique person ID.
    func find(name: String, limit: Int = 10) -> [Player] {
        players.filter { $0.matchesName(name) }
            .sorted { $0.currentAbility > $1.currentAbility }
            .prefix(limit)
            .map { $0 }
    }

    /// The one player meant by this name, when there is exactly one.
    func findOne(name: String) -> Player? {
        let hits = find(name: name, limit: 2)
        return hits.count == 1 ? hits[0] : nil
    }
}
