import Foundation

/// A price for one prize title. Same rules as engine/match.py.
struct PriceMatch {
    enum Status { case matched, check, unknown }
    var status: Status
    var names: [String] = []
    var price = 0.0  // best single estimate
    var low = 0.0
    var high = 0.0
    var why = ""
    var source = ""  // where the price comes from
    var date = ""
    var isSealed = false
    var other: SecondPrice?

    static func unknown(_ why: String) -> PriceMatch { PriceMatch(status: .unknown, why: why) }
}

/// Another source's price for the same product. It never replaces the main price.
struct SecondPrice: Decodable {
    var price: Double
    let source, date: String
}

/// Matches a seller's prize title to products in the price list.
/// A wrong match gives a confident wrong answer, so doubt is reported, not hidden.
final class Catalog {
    struct Item: Decodable {
        let id: Int?  // nil for prices entered by hand
        let name, set: String
        var low, high: Double
        let sealed: Bool
        let number, grade, type: String?
        let words, more: [String]
        let promo, odd, multi: Bool
        var source: String?        // nil means TCGplayer's market price
        var date: String?          // nil means as of the last update
        let other: SecondPrice?
        var asking: Bool?          // a shop's price, not a sale
        let japanese, korean: Bool?
        let estimate: Bool?        // worked out from the price of a whole box
        let bulk: [Double]?        // low and high price per pack when bought by the box
        let often: Bool?           // a graded card that sells about daily
        var listing: Double?       // the cheapest one for sale
        var hasPrice: Bool { high > 0 }  // products without one are kept so their titles do not match another
    }
    private static let disagree = 1.15  // flag a price when two sources differ by more than this ratio
    private static let spread = 1.35   // flag a price whose own range is wider than this ratio
    private static let listing = 1.25  // flag a market price when the cheapest copy for sale costs this much more
    private static let weak = 0.8      // flag a match when the title fits the product less well than this
    private static let old = 14        // flag a price older than this many days
    private static let margin = 0.25   // assumed error for estimates, shop, graded and old prices; a guess, not measured

    private struct File: Decodable {
        let updated: String
        let groups: [String]
        let items: [Item]
        let vocab: [String: Int]
        let species: [String]
    }

    private(set) var updated: String
    let sets: [String]  // where to refresh prices, such as "85/23637": TCGplayer's category and set
    private var items: [Item]
    private let oldest: String  // a price from before this day is old
    private let vocab: [String: Int]
    private let species: Set<String>  // Pokemon names
    private let index: [String: [Int]]
    private var done: [String: PriceMatch] = [:]

    init(data: Data, today: Date = Date()) throws {
        oldest = String(ISO8601DateFormatter().string(from: today.addingTimeInterval(-86400 * Double(Self.old))).prefix(10))
        let file = try JSONDecoder().decode(File.self, from: data)
        updated = file.updated
        sets = file.groups
        items = file.items
        vocab = file.vocab
        species = Set(file.species)
        var index: [String: [Int]] = [:]
        for (k, item) in file.items.enumerated() {
            for word in item.words + item.more { index[word, default: []].append(k) }
        }
        self.index = index
    }

    /// Replaces older market prices. A product missing from the update keeps its last price.
    func apply(_ update: PriceUpdate) {
        guard update.updated > updated else { return }
        let before = String(updated.prefix(10))
        updated = update.updated
        for i in items.indices {
            guard let id = items[i].id else { continue }
            if let price = update.prices[id], price.count >= 2 {
                items[i].low = price[0]
                items[i].high = price[1]
                items[i].listing = price.count > 2 ? price[2] : nil
                items[i].date = nil
                items[i].source = nil
                items[i].asking = nil
            } else if items[i].date == nil {
                items[i].date = before  // so the old price does not look new
            }
        }
        done = [:]
    }

    func id(of name: String) -> Int? { items.first { $0.name == name }?.id }

    /// Titles repeat in every frame, so each one is matched once.
    func match(_ title: String) -> PriceMatch {
        if let old = done[title] { return old }
        let new = search(title)
        done[title] = new
        return new
    }

    // MARK: - Words

    private static let phrases: [(String, String)] = [
        (#"\be\.?t\.?b\.?s?\b"#, "elite trainer box"), (#"\bspc\b"#, "super premium collection"),
        (#"\bupc\b"#, "ultra premium collection"), (#"\bbwr\b|\bblack white rare\b"#, "blackwhiterare"),
        (#"\bsir\b|\bspecial illustration rare\b"#, "specialillustrationrare"),
        (#"\bsar\b"#, "special art rare"), (#"\bir\b|\billustration rare\b"#, "illustrationrare"),
        (#"\b(alt|alternate) (full )?art\b|\baa\b"#, "alternate full art"),
        (#"\bcc\b"#, "classic collection"), (#"\bfa\b"#, "full art"),
        (#"\bpc (?=elite trainer)"#, "pokemon center "),
        (#"\bvan gogh\b"#, "grey felt hat"), (#"\btag team\b"#, ""),
        (#"\bgem\W*(pack\W*)?(volume|vol|v)?\W*(?=\d)"#, "gem pack vol "),
        (#"\bpkc\b"#, "pokemon center"),
        (#"\bfirst partner box\b"#, "first partner illustration collection"),
        (#"\bm (?=\w+[ -]ex\b)"#, "mega "), (#"\bcoin sets?\b"#, "coinset"),
        (#"\bfur\b"#, "futuristic rare"), (#"\bgold star\b"#, "star"),
        (#"\bkr\b"#, "korean"), (#"\bsymphony\b"#, "symphonia"),
        (#"\bsleeves?\b"#, "sleeved"), (#"\b30(th)? anniv\w*"#, "30th celebration"),
    ]
    private static let types = words("box pack bundle tin blister display case collection deck coinset")
    // Words that change what the product is. If the title lacks one, the plain version is meant.
    private static let special = words("""
        case mini display code jumbo sleeved half costco sam club dollar general center exclusive international \
        retail championship stamped stamp prize set fun build blister deck world
        """)
    // If the title has one and the product does not, its price is for another version.
    private static let versions = words("case display jumbo sleeved half center stamped")
    // Words that only sealed products use, for titles whose last word was cut off.
    private static let boxed = words("premium deluxe special sticker poster pin international center illustration")
    private static let kinds = words("gx vmax vstar")  // a GX box is never a VMAX box
    private static let cut = 33  // phones drop the end of titles about this long, often without a "…"
    private static let opened = "opened|unsealed|empty"
    private static let aBit = #"(?:minor|slight|slightly|small|tiny|light)\s+"#
    private static let part = #"(?:(?:box|wrap|seal|shrink|plastic|corner|edge)s?\s+)?"#
    private static let slight = "imp|den|ding|scuff|scratch|creas|worn|wear|tear|bent|corner|edge|flaw|blemish|" + aBit
    private static let flaw = #"imperf\w*|damag(?!e (?:pump|mover|counter))\w*|dmg|dent(?:s|ed)?|ding(?:s|ed)?|crush\w*|smash\w*|squish\w*|torn|tears?|ripped|"#
        + #"creas\w*|scuff\w*|scratch\w*|worn|flaw\w*|defect\w*|blemish\w*|"# + opened
    private static let spot = "corners?|edges?|wear|bent|holes?|faded"  // also found in names, so only a flaw in brackets or after "slight"
    /// The words themselves, with any brackets around them. The end may be cut off, as in "(Imperfec…" and "(SLIGHT CORNER D".
    private static let condition = [
        #"(?i)\([^()]*?\b((?:\#(aBit))?\#(part)(?:\#(flaw)))\b[^()]*(?:\)|$)"#,
        #"(?i)\(\s*((?:slight|slightly|minor|tiny)\b[^()]*|(?:\#(aBit))?(?:\#(spot))\b[^()]*)(?:\)|$)"#,
        #"(?i)\((imp\w*|dam\w*|dent?|cru\w*|corn\w*|cre|crea|scu\w*|(?:slight|small|minor)\w*(?: \w+)?)\W*$"#,
        #"(?i)\b((?:\#(aBit))?\#(part)(?:\#(flaw)))\b"#, #"(?i)\b((?:\#(aBit)|w/ ?|with (?:an? )?)(?:\#(spot)))\b(?: \w{1,3}$)?"#,
    ]
    // Price the good version, then take off 10 to 15%. Which of the two is a judgement.
    private static let slightOff = 10, damagedOff = 15
    // Not a guess: a seller's display showed the Super-Premium Collection.
    private static let prismaticSP = #"(?i)\b(prismatic (?:evolutions? )?)sp(?= coll)"#
    // "HALF CASE OF SEALED HEAT WAVE KR - 450", with the word "packs" cut off. 151 is a set.
    private static let caseNumber = #"\b(?:half )?case\b(?: of\b)?(.*[a-z].*?)-\s*(?!151\b)(\d{3})\W*$"#
    /// Readings that are likely but not certain: pattern, what replaces it, and what to say about it.
    private static let readings = [
        (#"(?i)^\W*O\s+(?=[A-Za-z])"#, "", "Ignored a stray \"O\" in front"),
        (#"(?i)\b(?:upc|spc|etb|ultra premium collection|super premium collection|elite trainer box)\s+promo?\s*$"#, "promo",
         "Taken to be the promo card from the box, not the box"),
    ]
    /// Short forms that are probably, but not surely, the first reading: pattern, name, first and second reading.
    private static let guesses = [
        (#"(?i)\bsp(?= coll)"#, "Super-Premium", "super premium", "special"),
        (#"(?i)\bpkc\b"#, "Pokemon Center", "pokemon center", " "),
    ]
    private static let japanese = #"\b(jp|jpn|jap|japan|japanese)\b"#
    private static let filler = words("""
        the a of and with random lot sealed raw nm ch chinese english en pokemon tcg mega evolution promo card sv me mar holo
        """)
    // Cyrillic letters that look like Latin ones. The phone sometimes reads "30TH" with them.
    private static let cyrillic = Dictionary(uniqueKeysWithValues: zip("завекмнорстухі", "3abekmhopctyxi"))
    // "HALF CASE OF INFERNO X -400 (KR)PACKS"
    private static let caseOfPacks = #"\b(?:half )?case\b(?: of\b)?(.*?)(\d{2,4})\W*((?:kr|korean)?\W*packs?)\b"#
    private static let lookalike: [Character: Character] = ["0": "o", "1": "i", "5": "s", "8": "b"]

    private static func words(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }

    private static func fold(_ s: String) -> String {
        String(String.UnicodeScalarView(String(s.lowercased().map { cyrillic[$0] ?? $0 }).decomposedStringWithCompatibilityMapping.unicodeScalars
            .filter { $0.properties.canonicalCombiningClass == .notReordered })).replacing(#"\b3oth\b"#, "30th")
    }

    private static func tokens(_ text: String) -> [String] {
        var s = fold(text).replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s", with: "")
        for (pattern, to) in phrases { s = s.replacing(pattern, to) }
        return s.all(#"[a-z]+\d+[a-z]*|\d+(?:th|st|nd|rd)\b|[a-z]+|\d+"#).map {
            $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : $0
        }
    }

    /// Fixes one misread letter in a word the price list has never seen.
    private func repair(_ w: String) -> String {
        if vocab[w] != nil || w.first("[a-z]") == nil || w.first(#"^(\d+(x|st|nd|rd|th)|[a-z]{1,4}\d+)$"#) != nil { return w }
        let letters = Array(w)
        let plain = String(letters.map { Self.lookalike[$0] ?? $0 })
        if vocab[plain] != nil { return plain }
        if letters.count < 3 { return w }
        let abc = Array("abcdefghijklmnopqrstuvwxyz")
        var near = Set<String>()
        func add(_ s: [Character]) {
            let word = String(s)
            if vocab[word] != nil, letters.count > 3 || word.contains("l") { near.insert(word) }
        }
        for i in letters.indices {
            for c in abc { add(Array(letters[..<i]) + [c] + Array(letters[(i + 1)...])) }
        }
        if letters.count >= 5 {  // "lucairo"
            for i in 0..<(letters.count - 1) {
                add(Array(letters[..<i]) + [letters[i + 1], letters[i]] + Array(letters[(i + 2)...]))
            }
        }
        if letters.count >= 6 {
            for i in letters.indices { add(Array(letters[..<i]) + Array(letters[(i + 1)...])) }
        }
        if letters.count >= 5 {  // "heros"
            for i in 0...letters.count {
                for c in abc { add(Array(letters[..<i]) + [c] + Array(letters[i...])) }
            }
        }
        return near.max { (vocab[$0]!, $1) < (vocab[$1]!, $0) } ?? w
    }

    private func repairAll(_ s: String) -> String { s.replacingEach("[a-z0-9]+", repair) }

    /// Puts back together a word that was read as two, such as "p in".
    private func join(_ text: String) -> String {
        func known(_ w: String) -> Bool { w.count > 1 && vocab[w] != nil }
        func isWord(_ w: String) -> Bool { !w.isEmpty && w.allSatisfy(\.isLetter) }
        var out: [String] = []
        for part in text.split(separator: " ", omittingEmptySubsequences: false).map(String.init) {
            if let last = out.last, isWord(last), isWord(part), known(last + part), !(known(last) && known(part)) {
                out[out.count - 1] += part
            } else {
                out.append(part)
            }
        }
        return out.joined(separator: " ")
    }

    /// Completes a product word that was cut off, such as "collectio" or "elite trainer".
    private static func finish(_ tok: [String]) -> [String] {
        guard let last = tok.last else { return tok }
        let box = ["elite", "trainer", "box"], before = tok.dropLast().last ?? ""
        if last == "elite" || tok.suffix(2) == ["elite", "trainer"] { return tok[..<tok.firstIndex(of: "elite")!] + box }
        if last.count >= 2, "elite".hasPrefix(last) { return tok.dropLast() + box }
        if boxed.contains(before), "collection".hasPrefix(last) { return tok.dropLast() + ["collection"] }
        if before == "single", last == "pack" { return tok + ["blister"] }
        if before == "pack", "blister".hasPrefix(last) { return tok.dropLast() + ["blister"] }
        for (word, size) in [("collection", 4), ("bundle", 3), ("blister", 2)]
        where last.count >= size && word.hasPrefix(last) { return tok.dropLast() + [word] }
        return tok
    }

    // MARK: - Matching

    private func weight(_ t: String) -> Double {
        let idf = index[t].map { log(Double(items.count) / Double($0.count)) } ?? 6
        return idf * (Self.filler.contains(t) ? 0.25 : 1)
    }

    private func score(_ tok: [String], _ item: Item, cutOff: Bool) -> Double {
        let query = Set(tok), all = Set(item.words + item.more)
        let last = cutOff ? tok.last : nil  // may be a fragment, such as "colle"
        var want = 0.0, hit = 0.0
        for t in query {
            let w = weight(t)
            want += w
            if all.contains(t) || (t == last && all.contains { $0.hasPrefix(t) }) { hit += w }
        }
        let extra = item.words.filter { word in !query.contains(word) && !(last.map { word.hasPrefix($0) } ?? false) }
        var penalty = item.odd || extra.contains(where: Self.special.contains) ? 0.12 : 0
        penalty += 0.015 * Double(extra.filter { !Self.filler.contains($0) && !Self.special.contains($0) }.count)
        if item.sealed, !query.intersection(Self.kinds).isSubset(of: all) { penalty += 0.1 }
        // A box for two Pokemon is not the box for one.
        if !query.isDisjoint(with: species) { penalty += 0.05 * Double(extra.filter(species.contains).count) }
        return want > 0 ? hit / want - penalty : 0
    }

    /// Sets the condition aside, then looks for English products first. A Japanese one is used if the title says so or nothing else fits.
    private func search(_ title: String) -> PriceMatch {
        for pattern in Self.condition {
            if let said = title.first(pattern), let word = said[1]?.lowercased() {
                let rest = title.replacingFirst(said[0]!, " ").trimmingCharacters(in: .whitespaces)
                return worn(anyLanguage(rest), word)
            }
        }
        let r = anyLanguage(title)
        let known = Self.types.union(Self.versions).union(Self.words("cn ch chinese kr korean japanese jp lot"))
        guard r.status == .unknown, let note = title.first(#"\(([A-Za-z ,.'&-]+)(?:\)|$)"#), let words = note[1],
              known.isDisjoint(with: Self.tokens(words)) else { return r }
        // The note is in words this does not know, so price the product without it, and say so.
        var plain = anyLanguage(title.replacingFirst(note[0]!, " ").trimmingCharacters(in: .whitespaces))
        guard plain.status != .unknown else { return plain }
        plain.low *= Double(100 - Self.damagedOff) / 100
        plain.why = (["Priced without the words \"\(words.trimmingCharacters(in: .whitespaces).lowercased())\""]
            + (plain.status == .check ? [plain.why] : [])).joined(separator: ". ")
        plain.status = .check
        return plain
    }

    /// Market prices are for good condition. A flawed sealed product is taken as worth 10 or 15% less.
    /// An opened one, and any flaw on a single card, can cost far more, so those get a range that reaches lower.
    private func worn(_ match: PriceMatch, _ word: String) -> PriceMatch {
        guard match.status != .unknown else { return match }
        var r = match, notes: [String]
        let isOpened = word.first(Self.opened) != nil, word = word.trimmingCharacters(in: .whitespaces)
        if r.isSealed, !isOpened {
            let off = word.first("^(?:\(Self.slight))") != nil ? Self.slightOff : Self.damagedOff
            notes = ["\(off)% taken off because the title says \"\(word)\". The \(off)% is an assumption"]
            let keep = Double(100 - off) / 100
            r.low *= keep
            r.high *= keep
            r.price *= keep
        } else {
            let part = isOpened ? 0.1 : 0.5
            notes = ["Title says \"\(word)\", assumed to be worth \(isOpened ? "a tenth" : "half") to all of the usual price"]
            r.low *= part
            r.price *= (1 + part) / 2
            r.status = .check
        }
        if match.status == .check { notes.append(match.why) }
        r.why = notes.joined(separator: ". ")
        return r
    }

    private func anyLanguage(_ title: String) -> PriceMatch {
        let title = title.replacing(Self.prismaticSP, "$1super premium")
        for (pattern, to, note) in Self.readings {
            let plain = title.replacing(pattern, to)
            guard plain != title else { continue }
            var r = anyLanguage(plain)
            guard r.status != .unknown else { return r }
            r.why = ((r.status == .check && !r.why.isEmpty ? [r.why] : []) + [note]).joined(separator: ". ")
            r.status = .check
            return r
        }
        for (pattern, name, first, second) in Self.guesses {
            guard let said = title.first(pattern)?[0] else { continue }
            var r = anyLanguage(title.replacingFirst(said, first))
            let other = anyLanguage(title.replacingFirst(said, second))
            guard r.status != .unknown else { return r }
            r.why = ((r.status == .check ? [r.why] : []) + ["\"\(said.uppercased())\" taken to mean \(name)"]).joined(separator: ". ")
            r.status = .check
            if other.status != .unknown {
                r.low = min(r.low, other.low)
                r.high = max(r.high, other.high)
            }
            return r
        }
        if Self.fold(title).first(Self.japanese) != nil { return find(title, japanese: true) }
        let english = find(title, japanese: false)
        guard english.status == .unknown else { return english }
        var other = find(title, japanese: true, least: Self.weak)
        guard other.status != .unknown else { return english }
        let note = "Only a Japanese version was found"
        other.why = other.status == .check ? "\(note). \(other.why)" : note
        other.status = .check
        return other
    }

    private func find(_ title: String, japanese: Bool, least: Double = 0.62) -> PriceMatch {
        if let match = look(title, japanese, least, .any) { return match }
        // Cut off before it said what it is, so try the boxes first.
        var r = look(title, japanese, least, .boxed)!
        if r.status == .unknown { r = look(title, japanese, least, .card)! }
        if r.status == .matched {
            r.status = .check
            r.why = "Title is cut off, so it may be a different product"
            r.low *= 1 - Self.margin
            r.high *= 1 + Self.margin
        }
        return r
    }

    private enum Kind { case any, boxed, card }

    /// Nil means the title was cut off before it said whether it is a box or a card. Only `.any` gives nil.
    private func look(_ title: String, _ japanese: Bool, _ least: Double, _ look: Kind) -> PriceMatch? {
        let whole = Self.fold(title.replacing("[… ]+$", "")).replacing(Self.japanese, " ").trimmingCharacters(in: .whitespaces)
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let end = whole.first("[a-z]+$")?[0]
        let cutOff = trimmed.hasSuffix("…")
            || (trimmed.unicodeScalars.count >= Self.cut && end.map { !Self.types.contains(Self.tokens($0)[0]) } ?? false)
        let fragment = cutOff ? end ?? "" : ""  // not a misspelling
        var text = repairAll(join(String(whole.dropLast(fragment.count)).replacing(#"\s+"#, " "))) + fragment

        var times = 1, lot: String?
        if let m = text.first(#"^\(?\s*(\d+)\s*x\b\s*([^)]*lot\))?"#) {
            times = Int(m[1] ?? "") ?? 1
            lot = m[2]
            text = String(text.dropFirst(m[0]!.count))
            if lot != nil {  // "(2X UPC LOT) ... BUNDLE" names the lot twice
                text = text.trimmingCharacters(in: .whitespaces).replacing(#"\bbu(n(d(l(e)?)?)?)?$"#, "")
            }
        }
        var packs = text.first(Self.caseOfPacks)
        let isCut = packs == nil && Self.types.intersection(Self.tokens(text)).isSubset(of: ["case"])
        if isCut { packs = text.first(Self.caseNumber) }
        if let packs {  // sold by the case, so price it by the number of packs
            times *= Int(packs[2]!) ?? 1
            text = text.replacingFirst(packs[0]!, "\(packs[1]!) \(isCut ? "pack" : packs[3]!)")
        }
        var grade: String?
        if let g = text.first(#"\b(psa|cgc|bgs|sgc)\s*(10|[1-9](?:\.5)?)\b"#) {
            grade = "\(g[1]!) \(g[2]!)".uppercased()
            text = text.replacingOccurrences(of: g[0]!, with: " ")
        }
        text = text.replacing(#"\b(gem\b[ a-z]*)#"#, "$1 ")  // "GEM #4" is a volume, not a card number
        var number: String?
        if let n = text.first(#"#\s*([a-z]*\d+)"#) ?? text.first(#"(?<!\d)((?:gg|tg)?\d{1,3})/(?:gg|tg)?\d{2,3}\b"#)
            ?? text.first(#"\b((?:gg|tg|h|sm|swsh|svp|rc)\d+)\b"#) {
            number = n[1]!.replacing(#"(?<![1-9])0+(?=\d)"#, "")
            text = text.replacingOccurrences(of: n[0]!, with: " ")
        }
        var tok = Self.tokens(text.replacing(#"\(?random\w*\)?"#, " "))
        if let mystery = mystery(text, tok, japanese, Double(times)) { return mystery }
        let korean = tok.contains("korean")  // never priced as the Japanese or English version
        if cutOff { tok = Self.finish(tok) }
        let found = Self.types.intersection(tok).subtracting(tok.contains("classic") ? ["collection"] : [])
        let promo = tok.contains("promo")
        let sealed = number == nil && grade == nil && !promo
            && (!found.isEmpty || lot != nil || look == .boxed || (cutOff && !Self.boxed.isDisjoint(with: tok)))
        if cutOff, look == .any, !sealed, number == nil, grade == nil, !promo { return nil }

        if number == nil, let either = text.first(#"(\w+)/(\w+)"#) {
            if !sealed { return pair(text, japanese) }
            // "DAY/NIGHT BUNDLE" means one of each, so price both and combine.
            let whole = repairAll(Self.fold(title))
            let a = find(whole.replacingOccurrences(of: either[0]!, with: either[1]!), japanese: japanese)
            let b = find(whole.replacingOccurrences(of: either[0]!, with: either[2]!), japanese: japanese)
            if a.status != .unknown, b.status != .unknown {
                let doubt = [a, b].first { $0.status == .check }
                return PriceMatch(status: doubt == nil ? .matched : .check, names: a.names + b.names,
                                  price: (a.price + b.price) / 2, low: (a.low + b.low) / 2, high: (a.high + b.high) / 2,
                                  why: doubt?.why ?? "One of each version",
                                  source: a.source, date: a.date)
            }
        }
        if tok.isEmpty { return .unknown("No readable name") }
        if let lot {
            tok = tok.filter { !Self.types.contains($0) } + Self.tokens(lot).filter { $0 != "lot" }
        }

        let type = tok.last(where: Self.types.contains)
        let volumes = tok.filter { $0.allSatisfy(\.isNumber) }  // Gem Pack 4 is not Gem Pack 6
        let allowsMulti = tok.contains("set") || text.first(#"\d[ -]?pack"#) != nil  // "3-pack blister"
        let pokemon = species.intersection(cutOff ? tok.dropLast() : tok[...])
        let ids = Set(tok.compactMap { index[$0] }.sorted { $0.count < $1.count }.prefix(4).joined())
        func fits(_ item: Item) -> Bool {
            guard (item.japanese ?? false) == japanese, (item.korean ?? false) == korean, item.sealed == sealed, item.grade == grade,
                  number == nil || item.number == number, !promo || item.promo else { return false }
            func has(_ word: String) -> Bool { item.words.contains(word) || item.more.contains(word) }
            guard pokemon.allSatisfy(has) else { return false }
            guard sealed else { return true }
            return (type == nil || item.type == type || Self.isSame(type, item.type)) && volumes.allSatisfy(has)
                && (allowsMulti || !item.multi)
        }
        var scored = ids.map { items[$0] }.filter(fits).map { item in
            (score: score(tok, item, cutOff: cutOff) - (sealed && type != nil && item.type != type ? 0.05 : 0), item: item)
        }.sorted { ($1.score, $0.item.name, $0.item.set) < ($0.score, $1.item.name, $1.item.set) }

        // Another box for that Pokemon is a usable guess, and is marked as one.
        let least = sealed && !pokemon.isEmpty ? min(least, 0.5) : least
        guard let first = scored.first, first.score >= least else {
            return .unknown(grade != nil && scored.isEmpty ? "No \(grade!) price" : korean ? "No Korean price for this" : "No close match")
        }
        if !first.item.hasPrice, first.score < 0.9 {  // not surely the product nobody has a price for
            let priced = scored.filter { $0.item.hasPrice && $0.score >= least }
            if !priced.isEmpty { scored = priced }
        }
        let best = scored[0].score
        var top = scored.filter { $0.score >= best - 0.02 }.map(\.item)
        if !top.contains(where: \.hasPrice) {  // the right product, but nobody knows its price
            let exact = top[0]
            scored = scored.filter {
                $0.item.set == exact.set && $0.item.hasPrice
                    && Set($0.item.words).symmetricDifference(exact.words).isSubset(of: Self.versions)
            }
            guard let plain = scored.first else { return .unknown("TCGplayer has no price for \(exact.name)") }
            top = [plain.item]
        }
        let isPartlyPriced = top.contains { !$0.hasPrice }
        scored = scored.filter { $0.item.hasPrice }
        top = top.filter(\.hasPrice)
        let others = scored.dropFirst(top.count)
        var near: [Item] = []
        if cutOff, sealed, lot == nil {  // the hidden words may name the dearer version
            near = scored.filter { $0.score >= best - 0.15 && $0.item.words.contains("center") }.map(\.item)
        } else if !sealed, number == nil {
            near = others.filter { $0.score >= best - 0.15 }.map(\.item)
        } else if number != nil, top[0].high < 5 {  // sellers rarely list a cheap card, so suspect a stamped version
            near = others.filter { $0.score >= best - 0.2 }.map(\.item)
        }
        var r = result(top, near, Double(times), cutOff)
        doubt(&r, top, others.prefix(3).filter { $0.score >= best - 0.15 }.map(\.item), Double(times), best, Set(tok))
        if let packs {
            var why = "Counted as \(packs[2]!) packs"
            if let bulk = top[0].bulk {  // that many packs cost what the boxes cost, not the single-pack price
                r.low = bulk[0] * Double(times)
                r.high = bulk[1] * Double(times)
                r.price = (r.low + r.high) / 2
                r.status = .matched
                why += ", at the price per pack of a box"
            }
            r.why = r.status == .check ? "\(why). \(r.why)" : why
        }
        if isPartlyPriced {
            r.why = (r.status == .check ? [r.why] : []).joined() + (r.status == .check ? ". " : "") + "Some versions have no price"
            r.status = .check
        }
        return r
    }

    private static func isSame(_ a: String?, _ b: String?) -> Bool {
        (a == "box" && b == "collection") || (a == "collection" && b == "box")
    }

    /// A seller's own surprise pack. Nobody can look up its price, so a believable range is assumed.
    private func mystery(_ text: String, _ tok: [String], _ japanese: Bool, _ times: Double) -> PriceMatch? {
        let asian = Self.words("cn ch chinese kr korean")
        guard text.first(#"\b(random|mystery)\b"#) != nil, tok.contains("pack"),
              Set(tok).subtracting(asian).subtracting(Self.filler).isSubset(of: ["pack", "booster", "mystery"]) else { return nil }
        let (low, high) = japanese || !asian.isDisjoint(with: tok) ? (1, 10) : (3, 30)
        return PriceMatch(status: .check, names: ["Mystery pack"], price: Double(low) * times, low: Double(low) * times,
                          high: Double(high) * times, why: "Mystery pack, assumed to be worth $\(low) to $\(high)",
                          source: "Assumption")
    }

    private func result(_ top: [Item], _ near: [Item], _ times: Double, _ cutOff: Bool) -> PriceMatch {
        let mids = top.map { ($0.low + $0.high) / 2 }.sorted()
        let middle = (mids[(mids.count - 1) / 2] + mids[mids.count / 2]) / 2
        // With many possible versions, ignore the most extreme tenth at each end.
        let cut = top.count >= 10 ? top.count / 10 : (top.count > 5 ? 1 : 0)
        let low = top.map(\.low).sorted()[cut] * times
        let high = top.map(\.high).sorted()[top.count - 1 - cut] * times
        var r = PriceMatch(status: .matched, names: top.map { "\($0.name) (\($0.set))" },
                           price: middle * times, low: low, high: high)
        if top.count > 1, high > 1.35 * low {
            r.status = .check
            r.why = "\(top.count) versions fit this title"
        } else if times > 1, !top[0].sealed {
            r.status = .check
            r.why = "Several copies of a single card is unusual"
            r.low = low / times
        }
        let far = near.filter { !(low / 1.35 <= $0.high * times && $0.high * times <= high * 1.35) }
        if r.status == .matched, let alt = far.max(by: { $0.high < $1.high }) {
            r.status = .check
            r.why = "\(cutOff ? "Title is cut off" : "No card number"); could be \(alt.name)"
            r.low = min(low, far.map(\.low).min()! * times)
            r.high = max(high, alt.high * times)
        }
        r.isSealed = top[0].sealed
        r.source = top[0].source ?? "TCGplayer market price"
        r.date = top[0].date ?? String(updated.prefix(10))
        if top.count == 1, var other = top[0].other {
            other.price *= times
            r.other = other
        }
        return r
    }

    /// Adds every reason to doubt the price, and widens its range to match.
    private func doubt(_ r: inout PriceMatch, _ top: [Item], _ others: [Item], _ times: Double,
                       _ score: Double, _ words: Set<String>) {
        var why = r.status == .check ? [r.why] : []
        let first = top[0], isWide = r.high > Self.spread * r.low
        let missing = words.intersection(Self.versions).subtracting(first.words + first.more).min()
        if score < Self.weak, missing == nil {
            why.append("Title is not a close match")
            // It may be another product, so the range covers the next closest ones.
            r.low = min(r.price * 0.5, others.map { $0.low * times }.min() ?? .infinity)
            r.high = max(r.price * 1.5, others.map { $0.high * times }.max() ?? 0)
        }
        if first.asking == true { 
            why.append(first.source?.contains("lowest") == true ? "Only asking prices, no recent sales"
                       : "Shop asking prices, few or no sales found")
        }
        if first.estimate == true { why.append("Worked out from box prices") }
        let isRare = first.grade != nil && first.often != true  // some graded cards sell every day
        if isRare { why.append("Graded cards often have few sales") }
        if let missing { why.append("No price for the \(missing) version") }
        let isOld = !r.date.isEmpty && r.date < oldest
        if isOld { why.append("Price is from \(r.date)") }
        if isOld || missing != nil || first.asking == true || first.estimate == true || isRare {
            r.low = min(r.low, r.price * (1 - Self.margin))
            r.high = max(r.high, r.price * (1 + Self.margin))
        }
        if let other = r.other, max(r.price, other.price) > Self.disagree * min(r.price, other.price) {
            why.append("\(other.source) say $\(Int(other.price.rounded()))")
            r.low = min(r.low, other.price)
            r.high = max(r.high, other.price)
        }
        let listing = (first.listing ?? 0) * times
        if top.count == 1, listing > Self.listing * r.high {
            why.append("Cheapest for sale is $\(Int(listing.rounded()))")
            r.high = listing
        }
        if why.isEmpty, isWide {
            why.append(String(format: "Prices run from $%.2f to $%.2f", r.low, r.high))
        }
        if !why.isEmpty {
            r.status = .check
            r.why = why.joined(separator: ". ")
        }
    }

    /// "LUCARIO/GARDEVOIR PROMO SET" is two prizes in one.
    private func pair(_ text: String, _ japanese: Bool) -> PriceMatch {
        let slash = text.firstIndex(of: "/")!
        let b = String(text[text.index(after: slash)...]).replacing(#"\bset\b"#, "")
        let shared = b.all(#"\w+"#).dropFirst().joined(separator: " ")
        let one = find("\(text[..<slash]) \(shared)", japanese: japanese), two = find(b, japanese: japanese)
        if one.status == .unknown || two.status == .unknown { return .unknown("Two prizes in one title") }
        return PriceMatch(status: .check, names: one.names + two.names, price: one.price + two.price,
                          low: one.low + two.low, high: one.high + two.high, why: "Two prizes in one title",
                          source: one.source, date: one.date)
    }
}

// MARK: - Regular expressions

private var compiled: [String: NSRegularExpression] = [:]
private let lock = NSLock()

private func regex(_ pattern: String) -> NSRegularExpression {
    lock.lock()
    defer { lock.unlock() }
    if let old = compiled[pattern] { return old }
    let new = try! NSRegularExpression(pattern: pattern)
    compiled[pattern] = new
    return new
}

private extension String {
    var whole: NSRange { NSRange(startIndex..., in: self) }

    /// The first match and its groups, or nil.
    func first(_ pattern: String) -> [String?]? {
        regex(pattern).firstMatch(in: self, range: whole).map { m in
            (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } }
        }
    }

    func all(_ pattern: String) -> [String] {
        regex(pattern).matches(in: self, range: whole).map { String(self[Range($0.range, in: self)!]) }
    }

    func replacing(_ pattern: String, _ to: String) -> String {
        regex(pattern).stringByReplacingMatches(in: self, range: whole, withTemplate: to)
    }

    func replacingFirst(_ part: String, _ to: String) -> String {
        range(of: part).map { replacingCharacters(in: $0, with: to) } ?? self
    }

    func replacingEach(_ pattern: String, _ change: (String) -> String) -> String {
        var out = "", from = startIndex
        for m in regex(pattern).matches(in: self, range: whole) {
            let r = Range(m.range, in: self)!
            out += self[from..<r.lowerBound] + change(String(self[r]))
            from = r.upperBound
        }
        return out + self[from...]
    }
}
