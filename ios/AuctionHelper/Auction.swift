import Foundation

/// How good a bet is, at the price the auction is likely to close at. Same rules as engine/value.py.
struct Rating: Equatable {
    enum Band: String {
        case great = "Great", good = "Good", soSo = "So-so", poor = "Poor"
        case unsure = "Unsure"    // doubtful prices could move it to another band
        case unknown = "Unknown"  // a prize has no price, and the rest does not rate Good by itself
    }
    var band: Band
    var lowBand, highBand: Band     // the bands if every unsure price is at its low end, and at its high end
    var price: Double               // the bid it is rated at
    var nextBid: Double?            // the lowest bid that can be placed now
    var sales: Int                  // past sales behind that price; 0 means it is only the next bid
    var isAboveUsual: Bool          // the next bid has already passed the usual close
    var cost: Double                // bid, tax and average shipping
    var worthLow, worthHigh: Double // average prize value
    var chanceLow, chanceHigh: Double // chance of a prize worth at least the bid, tax and its own shipping
    var isCloseRough: Bool          // too few past sales, and another close could change the rating
    var averageResult: Double       // prize value minus cost, on average
    var goodUpTo: Double            // highest bid that still rates Good at the low end; under $1 means none does
    var missingNeeds: Double        // what the prizes with no price must average for this price to rate Good
    var missing: [String]           // their titles, most prizes first

    static let good = 0.90
    static let recent = 8  // past sales used for the usual close

    static func band(_ back: Double) -> Band {
        back >= 1 ? .great : back >= good ? .good : back >= 0.75 ? .soSo : .poor
    }

    var headline: String {
        if band == .unknown, let first = missing.first {
            return "Unknown: \(first)\(missing.count > 1 ? " and \(missing.count - 1) more have" : " has") no price"
        }
        let low = worthLow / cost * 100, high = worthHigh / cost * 100
        let back = missing.isEmpty ? Self.span(low, high) : "at least \(Self.whole(low))"
        return "\(band.rawValue): \(back)¢ back per $1 spent"
    }
    var chance: String {
        let low = Self.percent(chanceLow), high = Self.percent(chanceHigh)
        let range = low == high ? "\(low)%" : "\(low)–\(high)%"
        return "\(range) chance of a prize worth $\(Self.whole(cost)) or more"
    }
    /// How the bid becomes the full cost, so the two are not confused.
    var payment: String {
        "$\(Self.whole(price)) \(sales > 0 && !isAboveUsual ? "usual close" : "next bid") = $\(Self.whole(cost)) with tax and shipping"
    }
    /// Only names a bid that can still be placed.
    var limit: String {
        let highest = goodUpTo.rounded(.down)
        if highest >= max(1, nextBid ?? 1) { return "Bid up to $\(Int(highest))" }
        let none = band == .unsure ? "No surely good bid" : "No good bid"
        return nextBid.map { "\(none) right now (lowest is $\(Self.whole($0)))" } ?? none
    }
    var money: String {
        let worth = missing.isEmpty ? "$\(Self.span(worthLow, worthHigh))" : "at least $\(Self.whole(worthLow))"
        return "Average prize \(worth), total cost $\(Self.whole(cost))"
    }
    var advice: String {
        if band == .unknown {
            return "Good only if \(missing.count == 1 ? "it is" : "those are") worth about $\(Int(missingNeeds.rounded()).formatted()) each"
        }
        return band == .unsure ? "\(lowBand.rawValue) to \(highBand.rawValue). \(limit)" : limit
    }
    /// Which bid the rating assumes, and how well that is known.
    var basis: String {
        if sales == 0 { return "No past sales read, so this uses the $\(Self.whole(price)) next bid. Open Sold" }
        if isAboveUsual { return "Uses the $\(Self.whole(price)) next bid, above the usual close" }
        let rough = sales < Self.recent ? ", a rough guess" : ""
        return "Usual close $\(Self.whole(price)), from \(sales) sale\(sales > 1 ? "s" : "")\(rough)"
    }

    private static func whole(_ x: Double) -> String { String(Int(x.rounded())) }
    private static func percent(_ x: Double) -> String { x > 0 && x < 0.01 ? "<1" : whole(x * 100) }

    /// "60" or "60–72" in whole numbers.
    private static func span(_ a: Double, _ b: Double) -> String {
        whole(a) == whole(b) ? whole(a) : "\(whole(a))–\(whole(b))"
    }
}

/// What the last spins won, and how the odds moved because those prizes are gone.
/// The rating already uses the prizes that are left, so this explains it and never adds to it.
struct RecentSpins: Equatable {
    static let most = 20, fewest = 5
    var count: Int
    var good: [String]            // prizes won that were worth the full cost of a bid
    var chanceBefore, chanceNow: Double  // of a prize worth the full cost
    var backBefore, backNow: Double      // value back per $1

    private func cents(_ x: Double) -> Int { Int((x * 100).rounded()) }
    private var wins: String { good.isEmpty ? "no good prizes" : good.count == 1 ? "1 good prize" : "\(good.count) good prizes" }
    var change: Int { cents(backNow) - cents(backBefore) }

    /// For the floating window.
    var line: String {
        let moved = change == 0 ? "Value back about the same" : "Value back \(change > 0 ? "up" : "down") \(abs(change))¢"
        return "Last \(count) spins: \(wins). \(moved)"
    }
    var details: [String] {
        func percent(_ x: Double) -> String { String(format: "%.1f%%", x * 100) }
        return ["Last \(count) spins: \(wins)" + (good.isEmpty ? "" : " (\(good.prefix(3).joined(separator: ", "))\(good.count > 3 ? " and more" : ""))"),
                "Chance of a prize worth the full cost: \(percent(chanceBefore)) before those spins, \(percent(chanceNow)) now",
                "Value back per $1: \(cents(backBefore))¢ before those spins, \(cents(backNow))¢ now",
                "Only the prizes that are gone change the odds. A streak does not make a good prize due."]
    }
}

/// A prize with the price found for it.
struct PricedPrize {
    var prize: Prize
    var match: PriceMatch
}

/// Everything read about one auction: prizes left, past winning bids and the current bid.
/// Buyer names are never kept.
struct Auction {
    private(set) var list = PrizeList()
    private(set) var pool: [PricedPrize] = []  // the last full list, minus prizes won since
    private(set) var closes: [Double] = []     // winning bids, newest first
    private(set) var bid: Double?              // what the next bid costs
    private(set) var left: Int?                // TikTok's own count on the auction card
    private(set) var rating: Rating?
    private(set) var isReadingList = false
    private(set) var differs = false           // the open list disagrees with the pool
    private(set) var recent: RecentSpins?      // nil when the last spins are not known well enough
    private(set) var isNew = false             // the app switched to this auction by itself
    var tax = 0.0                              // on the bid only, 0.09 for 9%

    private var total: Int?
    private var cardSeen = Date.distantPast
    private var pendingCard: [Int] = [], pendingCount = 0  // frames in a row with the same surprising count
    private var known: [String: Int] = [:]     // prize names on the last full list, with how many were left
    private var knownAvailable: Int?
    private var whole: [PricedPrize] = []      // the last full list, before any sales since
    private var wholeSold: Int?                // how many had been sold when it was read
    private var wins: [String] = []            // prizes won, newest first
    private var winsSold: Int?                 // the Sold count that `wins` goes up to
    private var cardTitle: CardTitle?, cardTitleFrames = 0
    private var titles: [CardTitle] = []       // recent prizes named on the auction card, newest last
    private var strangeFrames: [[String]] = [] // frames in a row whose prize list is not this auction's
    private var past: [Auction] = []           // earlier auctions, in case you go back to one
    private var sold: [Sale] = []
    private var soldCount: Int?
    private var countedPrice = false, countedPrize = false  // this sale is already recorded

    struct Sale: Equatable {
        var title: String
        var price: Double
    }

    /// "Surprise item · 3X PITCH BLAC… (3.60% chance)". The card names another prize every few seconds.
    private struct CardTitle: Equatable {
        var name: String
        var left: Int
    }

    /// False while the prize list on screen still has to be scrolled to the end.
    var isListKnown: Bool { list.isComplete || (list.available == poolCount && !differs) }

    var poolCount: Int { pool.reduce(0) { $0 + $1.prize.left } }
    var unpricedCount: Int { pool.reduce(0) { $0 + ($1.match.status == .unknown ? $1.prize.left : 0) } }
    /// Only what could change the decision, most urgent first. Everything else is in the app's details.
    var warnings: [String] {
        guard let rating else { return [] }
        var out = [listProblem].compactMap { $0 }
        if missed >= 3 || missedMatters {
            out.append("\(missed) sale\(missed > 1 ? "s" : "") missed\(missedMatters ? ", maybe a big prize" : ""). Tap Sold and scroll it")
        } else if differs {
            out.append("Scroll the whole prize list again")
        }
        if rating.band == .unknown { out.append(rating.advice) }
        if rating.band == .unsure { out.append("\(rating.lowBand.rawValue) to \(rating.highBand.rawValue). \(doubt)") }
        if rating.isCloseRough { out.append(rating.basis) }
        return out
    }

    /// Set when prizes are on the screen but can't be read, which must not look like a list that was never opened.
    var listProblem: String? {
        switch list.check.problem {
        case .noHeader: return "Move this window so the word Available above the prizes is not covered"
        case .rowsRejected: return "Can't read this prize list. Its rows look different"
        case .noRows: return pool.isEmpty ? "Can't read this prize list. No prizes found on it" : nil
        case nil: return nil
        }
    }

    /// True when the unsure prices could change the rating, or when there is no firm rating at all.
    var doubtMatters: Bool { rating.map { $0.band == .unsure || $0.band == .unknown } ?? true }

    /// The products with an unsure price, for the floating window. Empty when there are none.
    /// The rating itself names the prizes with no price.
    var doubt: String {
        func effect(_ rows: [PricedPrize]) -> Double {
            rows.reduce(0) { $0 + Double($1.prize.left) * ($1.match.high - $1.match.low) }
        }
        let unsure = pool.filter { $0.match.status == .check }
        // Sellers list one product under several titles, so group by the product found.
        let products = Dictionary(grouping: unsure) { $0.match.names }.values
            .sorted { (effect($0), $1[0].prize.title) > (effect($1), $0[0].prize.title) }
        guard !products.isEmpty else { return "" }
        let names = products.prefix(2).map { rows -> String in
            let title = rows[0].prize.title
            return title.count > 22 ? title.prefix(21) + "…" : title
        }.joined(separator: ", ")
        let more = products.count > 2 ? " and \(products.count - 2) more" : ""
        if !doubtMatters, let band = rating?.band { return "\(band.rawValue) even if these prices are a bit off: \(names)\(more)" }
        return "Not sure of \(unsure.reduce(0) { $0 + $1.prize.left }) of \(poolCount) prizes: \(names)\(more)"
    }
    var averageShipping: Double {
        pool.reduce(0) { $0 + Double($1.prize.left) * $1.prize.shipping } / Double(max(poolCount, 1))
    }
    /// Sales that happened while the auction card was not on screen.
    var missed: Int { max(0, poolCount - (left ?? poolCount)) }

    /// True when the prizes in the missed sales, if they were the dearest ones, would change the value a lot.
    private var missedMatters: Bool {
        guard missed > 0 else { return false }
        var gone = missed, lost = 0.0, all = 0.0
        for row in pool.sorted(by: { $0.match.price > $1.match.price }) {
            all += Double(row.prize.left) * row.match.price
            let n = min(gone, row.prize.left)
            lost += Double(n) * row.match.price
            gone -= n
        }
        return all > 0 && lost > 0.05 * all
    }

    private static let card = #/\b(\d[\d,]*)\s*/\s*(\d[\d,]*)\s*left/#.ignoresCase()
    private static let next = #/\bBid\s*\$\s*([\d,]+(?:\.\d\d)?)/#.ignoresCase()
    private static let starting = #/\$\s*([\d,]+(?:\.\d\d)?)\s*Starting bid/#.ignoresCase()
    private static let won = #/Winning bid\s*\$\s*([\d,]+(?:\.\d\d)?)/#.ignoresCase()
    private static let prize = #/here.?s your instant/#.ignoresCase()
    private static let named = #/^(?:.*\bitem\b\W*)?(.+?)\W*\(\s*(\d+\.\d+)\s*%\s*chance/#.ignoresCase()
    private static let soldTab = #/\bSold\s+([\d,]+)/#.ignoresCase()
    private static let price = #/\$\s*([\d,]+\.\d\d)\s*$/#
    private static let buyer = #/\*{2,}|^\W*\w{1,3}\W*$/#  // "ab******"

    /// `lines` runs from the top of the screen to the bottom.
    mutating func read(_ lines: [String], catalog: Catalog?, now: Date = Date()) {
        readCard(lines, now)
        isReadingList = list.read(lines)
        if isReadingList {
            checkRows(lines)
            // Prizes with identical titles can leave the count slightly short at the end of the list.
            let atEnd = lines.contains { $0.localizedCaseInsensitiveContains("No more items") }
            if list.isComplete || (atEnd && Double(list.counted) >= 0.95 * Double(list.available ?? 0)) {
                if isStrange(list.prizes, share: 0.2) {  // titles on a full list are read well
                    switchAuction("another prize list", keepingList: true)
                }
                pool = list.prizes.map { PricedPrize(prize: $0, match: .unknown("")) }
                known = Dictionary(list.prizes.map { ($0.name, $0.left) }, uniquingKeysWith: +)
                knownAvailable = list.available
                whole = pool
                wholeSold = lines.lazy.compactMap { $0.firstMatch(of: Self.soldTab) }.first.flatMap { Self.number($0.1) }.map { Int($0) }
                if let wholeSold, let winsSold, wholeSold > winsSold {  // some were won unseen
                    wins = []
                    self.winsSold = nil
                }
                isNew = false
            }
            // After a sale the pool was updated from the winner card, so check it against TikTok's rows.
            differs = list.prizes.contains { row in
                pool.contains { $0.prize.name == row.name } && !pool.contains { $0.prize.key == row.key }
            }
        } else {
            readSold(lines)
        }
        if let catalog {
            for i in pool.indices { pool[i].match = catalog.match(pool[i].prize.title) }
            rating = rate()
            recent = recentSpins(catalog)
        }
    }

    // MARK: - The auction card on the live screen

    private mutating func readCard(_ lines: [String], _ now: Date) {
        for (i, line) in lines.enumerated() {
            if let m = line.firstMatch(of: Self.card), let l = Self.number(m.1), let t = Self.number(m.2) {
                start(left: Int(l), total: Int(t), now)
            }
            if let m = line.firstMatch(of: Self.named), let chance = Double(m.2) { name(String(m.1), chance) }
            if let m = line.firstMatch(of: Self.won) {  // first, as "Winning bid $11" also holds "bid $11"
                if !countedPrice, let price = Self.number(m.1) { closes.insert(price, at: 0) }
                countedPrice = true
            } else if let m = line.firstMatch(of: Self.starting) ?? line.firstMatch(of: Self.next) {
                bid = Self.number(m.1)
                countedPrice = false
                countedPrize = false
            }
            if i > 0, line.contains(Self.prize), !countedPrize {
                countedPrize = true
                remove(lines[i - 1])
                wins.insert(PrizeList.clean(lines[i - 1]), at: 0)
                winsSold = winsSold.map { $0 + 1 }
            }
        }
    }

    /// Another total, more prizes than before, or far fewer than sales can explain, means another auction.
    private mutating func start(left new: Int, total newTotal: Int, _ now: Date) {
        guard new <= newTotal else { return }  // misread
        if let total, let left {
            let drop = left - new
            // One sale takes about 20 seconds, so this allows for twice as many.
            let isOther = total != newTotal || drop < 0 || Double(drop) > 10 + now.timeIntervalSince(cardSeen) / 10
            if isOther || drop > 3 {
                // One misread frame, or another product's card, must not change anything.
                pendingCount = pendingCard == [new, newTotal] ? pendingCount + 1 : 1
                pendingCard = [new, newTotal]
                guard pendingCount >= 3 else { return }
                if isOther { switchAuction("prize count") }
            }
        }
        pendingCount = 0
        cardSeen = now
        left = new
        total = newTotal
    }

    // MARK: - Another auction

    /// Starts over and keeps the old auction, in case you go back to it. The tax setting stays.
    private mutating func switchAuction(_ sign: String, keepingList: Bool = false) {
        var new = Auction()
        new.tax = tax
        new.isNew = true
        new.list.check = list.check
        if keepingList { new.list = list }
        new.list.check.restarts += 1
        new.list.check.lastRestart = sign
        new.isReadingList = isReadingList
        new.past = past
        if !pool.isEmpty {
            var old = self
            old.past = []
            old.titles = []
            old.strangeFrames = []
            old.pendingCount = 0
            new.past = Array((past + [old]).suffix(4))
        }
        self = new
    }

    /// Whether this auction's list has a prize with that name, which the card may have cut off.
    private func has(_ title: CardTitle) -> Bool {
        known.contains { name, left in
            guard title.left <= left + 1 else { return false }
            if name.count < 4 || title.name.count < 4 { return name == title.name }  // too short to compare
            let n = min(name.count, title.name.count)
            return PrizeList.similarity(String(name.prefix(n)), String(title.name.prefix(n))) >= 0.6
        }
    }

    /// True when more than this share of the rows, and at least two, are not on this auction's list.
    /// A few misread titles do not matter.
    private func isStrange(_ rows: [Prize], share: Double) -> Bool {
        guard !known.isEmpty else { return false }
        let strange = rows.filter { !has(CardTitle(name: $0.name, left: $0.left)) }.count
        return strange >= 2 && Double(strange) > share * Double(rows.count)
    }

    /// Two different prizes in a row that are not on the list mean another auction.
    private mutating func name(_ title: String, _ chance: Double) {
        let name = Prize(title: title, left: 0, probability: 0, shipping: 0).name
        guard name.count >= 4, let left, pendingCount == 0 else { return }
        let new = CardTitle(name: name, left: Int((chance * Double(left) / 100).rounded()))
        cardTitleFrames = new == cardTitle ? cardTitleFrames + 1 : 1
        cardTitle = new
        // The text blurs as it changes, so it must be read the same way twice.
        guard cardTitleFrames == 2, !titles.contains(where: { PrizeList.similarity($0.name, name) >= 0.6 }) || has(new) else { return }
        titles = titles.filter { $0.name != name }.suffix(5) + [new]
        if !known.isEmpty, titles.count >= 2, titles.suffix(2).allSatisfy({ !has($0) }) {
            let keep = (titles: Array(titles.suffix(2)), left: self.left, total: total, seen: cardSeen, bid: bid)
            switchAuction("prizes on the card")
            (titles, self.left, total, cardSeen, bid) = (keep.titles, keep.left, keep.total, keep.seen, keep.bid)
        }
        goBack()
    }

    /// Brings an earlier auction back when its size and the prizes named on the card all fit.
    private mutating func goBack() {
        guard isNew, pool.isEmpty, let left, let total else { return }
        // The old `left` may already hold the next auction's count, so compare with its list.
        guard let i = past.lastIndex(where: { old in
            old.total == total && left <= old.poolCount && titles.count >= (left == old.poolCount ? 2 : 3) && titles.allSatisfy(old.has)
        }) else { return }
        var old = past[i]
        old.past = past
        old.past.remove(at: i)
        old.tax = tax
        old.bid = bid
        old.left = left
        old.cardSeen = cardSeen
        var check = list.check
        check.returns += 1
        old.list.check = check
        self = old
    }

    /// The open list can show another auction too, when the card was never seen.
    private mutating func checkRows(_ lines: [String]) {
        strangeFrames = isStrange(list.seen, share: 0.5) ? strangeFrames + [lines] : []
        guard strangeFrames.count >= 3 else { return }
        let frames = strangeFrames, isClean = list.available != knownAvailable  // else the two lists are mixed
        switchAuction("rows of the prize list", keepingList: isClean)
        if !isClean { for frame in frames { list.read(frame) } }
    }

    /// Takes one won prize out of the pool. The card cuts long titles off.
    private mutating func remove(_ title: String) {
        let name = Prize(title: title, left: 0, probability: 0, shipping: 0).name
        guard name.count >= 3 else { return }
        let scores = pool.map { row -> Double in
            guard row.prize.left > 0 else { return 0 }
            return row.prize.name.hasPrefix(name) ? 1 : PrizeList.similarity(row.prize.name, name)
        }
        guard let best = scores.max(), best >= 0.8, let i = scores.firstIndex(of: best) else { return }
        pool[i].prize.left -= 1
        if pool[i].prize.left == 0 { pool.remove(at: i) }
    }

    // MARK: - The Sold tab

    private mutating func readSold(_ lines: [String]) {
        guard let start = lines.firstIndex(where: { $0.contains(Self.soldTab) }),
              let m = lines[start].firstMatch(of: Self.soldTab), let count = Self.number(m.1) else { return }
        var rows: [Sale] = [], title: String?, price: Double?
        for var line in lines[(start + 1)...] {
            if let m = line.firstMatch(of: Self.price) {
                price = Self.number(m.1)
                line = String(line[..<m.range.lowerBound])
            }
            if line.filter(\.isLetter).count >= 2, !line.contains(Self.buyer), !PrizeList.isNotTitle(line) {
                title = PrizeList.clean(line)
            }
            if let t = title, let p = price {
                rows.append(Sale(title: t, price: p))
                title = nil
                price = nil
            }
        }
        guard rows.count >= 2 else { return }
        if soldCount != Int(count) {
            soldCount = Int(count)
            sold = []
        }
        if sold.isEmpty { sold = rows } else { join(rows) }
        closes = sold.map(\.price)
        removeSold(Int(count))
        updateWins(Int(count))
    }

    /// Adds the newest rows of the Sold tab to the wins already known.
    private mutating func updateWins(_ count: Int) {
        let titles = sold.map(\.title)
        guard let known = winsSold else {
            (wins, winsSold) = (titles, count)
            return
        }
        guard count >= known else { return }  // an older copy of the tab
        let joined = titles.prefix(count - known) + wins
        // The two must agree where they overlap, or a win was missed.
        let fits = titles.count >= count - known && zip(titles, joined).allSatisfy { Self.isSame($0, $1) }
        wins = fits && joined.count > titles.count ? Array(joined) : titles
        winsSold = count
    }

    /// Titles are cut off at different lengths on the card, the list and the Sold tab.
    private static func isSame(_ a: String, _ b: String) -> Bool {
        let a = plain(a), b = plain(b)
        guard min(a.count, b.count) >= 3 else { return a == b }
        return a.hasPrefix(b) || b.hasPrefix(a) || PrizeList.similarity(a, b) >= 0.8
    }

    private static func plain(_ title: String) -> String { Prize(title: title, left: 0, probability: 0, shipping: 0).name }

    /// The Sold tab names every prize won since the list was read, so it settles which ones are gone.
    private mutating func removeSold(_ count: Int) {
        guard let wholeSold, count > wholeSold else { return }
        let since = count - wholeSold, before = whole.reduce(0) { $0 + $1.prize.left }
        // An older Sold tab must not put back a prize that was seen being won.
        guard sold.count >= since, since >= before - poolCount else { return }
        pool = whole
        for sale in sold.prefix(since) { remove(sale.title) }
    }

    /// Extends the sold list with a screen that overlaps its end by two rows or more.
    private mutating func join(_ rows: [Sale]) {
        for n in stride(from: min(sold.count, rows.count), to: 1, by: -1) {
            for at in stride(from: sold.count - n, through: 0, by: -1) where Array(sold[at..<(at + n)]) == Array(rows[..<n]) {
                if at + n == sold.count { sold += rows[n...] }
                return
            }
        }
    }

    // MARK: - The rating

    /// Median and middle half of the last eight sales, never under the next bid.
    var likelyClose: (price: Double, low: Double, high: Double)? {
        let recent = closes.prefix(Rating.recent).sorted()
        guard !recent.isEmpty else { return nil }
        let n = recent.count, cut = n / 4, floor = bid ?? 0
        return (max(floor, Self.median(recent)), max(floor, recent[cut]), max(floor, recent[n - 1 - cut]))
    }

    private func rate() -> Rating? {
        let count = Double(poolCount)
        guard count > 0, let price = likelyClose?.price ?? bid else { return nil }
        func average(_ value: (PricedPrize) -> Double) -> Double {
            pool.reduce(0) { $0 + Double($1.prize.left) * value($1) } / count
        }
        let shipping = average { $0.prize.shipping }
        let worth = average { $0.match.price }  // an unknown prize counts as $0
        let low = average { $0.match.status == .check ? $0.match.low : $0.match.price }
        let high = average { $0.match.status == .check ? $0.match.high : $0.match.price }
        let cost = price * (1 + tax) + shipping  // TikTok charges none on shipping, going by one order
        let missing = pool.filter { $0.match.status == .unknown }.sorted { $0.prize.left > $1.prize.left }
        let lowBand = Rating.band(low / cost), highBand = Rating.band(high / cost)
        var band = lowBand == highBand ? lowBand : .unsure
        // One expensive box with no price can change everything.
        if !missing.isEmpty, low / cost < Rating.good { band = .unknown }
        let recent = closes.prefix(Rating.recent), sales = recent.count
        func bandIf(closedAt close: Double) -> Rating.Band { Rating.band(low / (max(close, bid ?? 0) * (1 + tax) + shipping)) }
        let isRough = sales < 3 || (sales < Rating.recent && bandIf(closedAt: recent.min()!) != bandIf(closedAt: recent.max()!))
        // A prize with no price may or may not be worth it, so it only counts at the high end.
        func pays(_ row: PricedPrize, _ value: Double) -> Double { value >= price * (1 + tax) + row.prize.shipping ? 1 : 0 }
        let chanceLow = average { pays($0, $0.match.status == .check ? $0.match.low : $0.match.price) }
        let chanceHigh = average {
            $0.match.status == .unknown ? 1 : pays($0, $0.match.status == .check ? $0.match.high : $0.match.price)
        }
        return Rating(band: band, lowBand: lowBand, highBand: highBand, price: price, nextBid: bid, sales: sales,
                      isAboveUsual: sales > 0 && (bid ?? 0) > Self.median(recent.sorted()),
                      cost: cost, worthLow: low, worthHigh: high, chanceLow: chanceLow, chanceHigh: chanceHigh,
                      isCloseRough: isRough, averageResult: worth - cost,
                      goodUpTo: max(0, (low / Rating.good - shipping) / (1 + tax)),
                      missingNeeds: missing.isEmpty ? 0 : max(0, Rating.good * cost - worth) * count / Double(unpricedCount),
                      missing: missing.map(\.prize.title))
    }

    /// Puts the last prizes won back in the pool, to compare the odds then and now at the same cost.
    private func recentSpins(_ catalog: Catalog) -> RecentSpins? {
        guard let rating, missed == 0, unpricedCount == 0, wins.count >= RecentSpins.fewest else { return nil }
        let won = wins.prefix(RecentSpins.most).map { title in
            (title, (pool + whole).first { Self.isSame($0.prize.title, title) && $0.match.status != .unknown }?.match ?? catalog.match(title))
        }
        guard !won.contains(where: { $0.1.status == .unknown }) else { return nil }
        let left = Double(poolCount), before = left + Double(won.count), cost = rating.cost
        let value = pool.reduce(0) { $0 + Double($1.prize.left) * $1.match.price }
        let good = pool.reduce(0) { $0 + ($1.match.price >= cost ? Double($1.prize.left) : 0) }
        let goodWon = won.filter { $0.1.price >= cost }.map(\.0)
        return RecentSpins(count: won.count, good: goodWon,
                           chanceBefore: (good + Double(goodWon.count)) / before, chanceNow: good / left,
                           backBefore: (value + won.reduce(0) { $0 + $1.1.price }) / before / cost, backNow: value / left / cost)
    }

    private static func median(_ sorted: [Double]) -> Double {
        (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }

    private static func number(_ s: Substring) -> Double? { Double(s.replacingOccurrences(of: ",", with: "")) }
}
