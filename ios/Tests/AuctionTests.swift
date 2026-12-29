import XCTest
@testable import AuctionCore

/// Prize titles from real auctions, December 2026. Seller and buyer names are left out.
final class AuctionTests: XCTestCase {
    static let day = ISO8601DateFormatter().date(from: "2026-12-23T00:00:00Z")!
    static let catalog = try! Catalog(data: Data(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("../AuctionHelper/prices.json")), today: day)

    /// Prices are not in the repository, and these tests check exact ones, so they need one day's list.
    override func setUpWithError() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../AuctionHelper/prices.json")
        let start = (try? FileHandle(forReadingFrom: file).read(upToCount: 40)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        try XCTSkipUnless(start.contains("\"2026-12-22T"), "needs the price list of 2026-12-22, which can't be shared")
    }

    func auction(_ screens: [[String]]) -> Auction {
        var a = Auction()
        for lines in screens { a.read(lines, catalog: Self.catalog) }
        return a
    }

    let list = [
        "Available 143", "Sold 257",
        "Pikachu173/165", "1 left. Probability: 0.69%, $6.62 shipping",
        "Team Rocket's Crobat ex234/182", "1 left. Probability: 0.69%, $6.62 shipping",
        "Hydreigon ex169/086", "1 left. Probability: 0.69%, $6.62 shipping",
        "Eevee188/167", "1 left. Probability: 0.69%, $6.62 shipping",
        "Zamazenta VGG54/GG70", "1 left. Probability: 0.69%, $6.62 shipping",
        "Tirtouga106/086", "1 left. Probability: 0.69%, $6.62 shipping",
        "Alolan Exeggutor ex242/191", "1 left. Probability: 0.69%, $6.62 shipping",
        "Iron Hands ex154/131", "1 left. Probability: 0.69%, $6.62 shipping",
        "Prismatic Evolutions Booster Bundle", "1 left. Probability: 0.69%, $6.62 shipping",
        "Phantasmal Flames Booster Bundle", "2 left. Probability: 1.39%, $6.62 shipping",
        "Gem 6 Pack", "31 left. Probability: 21.67%, $6.62 shipping",
        "Chasing Glory Together Pack", "35 left. Probability: 24.47%, $6.62 shipping",
        "30th Celebration ETB", "1 left. Probability: 0.69%, $6.62 shipping",
        "Zorvex Singles Pack", "65 left. Probability: 45.45%, $6.62 shipping"]
    let sold = ["Available 143", "Sold 257", "Zorvex Singles Pack", "$11.00", "ab******", "Gem 6 Pack", "$11.00", "cd******",
                "$12.00", "Chasing Glory Together Pack", "ef******", "Gem 6 Pack $10.00", "cd******"]
    func card(_ left: Int, _ bid: String) -> [String] {
        ["2s $10 someone is winning", "Surprise item · Pikachu173/165 (0.69% chance)", "$6.62 shipping · Final sale",
         "\(left)/400 left", "Custom", bid]
    }

    func testRatingUsesPastSales() {
        let a = auction([card(143, "Bid $1"), list, sold])
        XCTAssertEqual(a.poolCount, 143)
        XCTAssertEqual(a.closes, [11, 11, 12, 10])
        XCTAssertEqual(a.rating?.price, 11)
        XCTAssertEqual(a.rating?.band, .unknown)  // the seller's mystery packs have no price
        XCTAssertEqual(a.rating?.headline, "Unknown: Zorvex Singles Pack has no price")
        XCTAssertEqual(a.rating?.basis, "Usual close $11, from 4 sales, a rough guess")
    }

    func testAlmostEmptyAuctionIsPoor() {
        let a = auction([["14/360 left", "Bid $60"], [
        "Available 14", "Sold 257",
        "30TH CELEBRATION BOOSTER PACK", "10 left. Probability: 71.42%, $4.85 shipping",
        "30TH CELEBRATION EX BOX (RANDOM…", "2 left. Probability: 14.28%, $7.99 shipping",
        "3X CHAOS RISING BOOSTER PACKS", "1 left. Probability: 7.14%, $7.99 shipping",
        "LUCARIO/GARDEVOIR MAR PROMO SET…", "1 left. Probability: 7.14%, $7.99 shipping"]])
        XCTAssertEqual(a.rating?.band, .poor)
        XCTAssertEqual(a.rating!.worthLow / a.rating!.cost, 0.2, accuracy: 0.03)
    }

    func testSaleUpdatesPoolAndPrices() {
        let won = ["someone won!", "Winning bid $13. See surprise now!"]
        let prize = ["Hydreigon ex169/086", "someone here's your instant surp..."]
        let a = auction([card(143, "Bid $1"), list, sold, card(143, "Bid $13"), won, won, prize, prize, card(142, "Bid $1")])
        XCTAssertEqual(a.poolCount, 142)
        XCTAssertFalse(a.pool.contains { $0.prize.title.hasPrefix("Hydreigon") })
        XCTAssertEqual(a.closes.first, 13)
        XCTAssertEqual(a.closes.count, 5)
        XCTAssertEqual(a.missed, 0)
    }

    func testNamesOnTheWheelAreIgnored() {
        let a = auction([list, ["Pikachu173/165", "Randomizing for someone..."]])
        XCTAssertEqual(a.poolCount, 143)
    }

    func testAnotherAuctionStartsOver() {
        let next = ["380/500 left", "Bid $1"]
        XCTAssertEqual(auction([card(143, "Bid $1"), list, next]).poolCount, 143)  // one frame may be a misread
        let a = auction([card(143, "Bid $1"), list, next, next, next])
        XCTAssertTrue(a.pool.isEmpty)
        XCTAssertEqual(a.list.check.restarts, 1)
    }

    func testTheSoldTabSettlesMissedSales() {
        // Sold while nothing was on screen: a big prize and a pack.
        let later = ["Available 141", "Sold 259", "30th Celebration ETB", "$15.00", "ab******", "Gem 6 Pack", "$11.00", "cd******",
                     "Zorvex Singles Pack", "$11.00", "ab******", "Gem 6 Pack", "$11.00", "cd******"]
        let start = [card(143, "Bid $1"), list, sold, card(141, "Bid $1")]
        let before = auction(start)
        XCTAssertEqual(before.missed, 2)
        XCTAssertTrue(before.warnings.contains("2 sales missed, maybe a big prize. Tap Sold and scroll it"))
        let a = auction(start + [later])
        XCTAssertEqual(a.missed, 0)
        XCTAssertEqual(a.poolCount, 141)
        XCTAssertFalse(a.pool.contains { $0.prize.title == "30th Celebration ETB" })
        XCTAssertEqual(a.pool.first { $0.prize.title == "Gem 6 Pack" }?.prize.left, 30)
        // Reading it again changes nothing, and neither does an older copy of the tab.
        XCTAssertEqual(auction(start + [later, later, sold]).poolCount, 141)
        // Only part of the new sales are on the screen, so nothing is taken out yet.
        XCTAssertEqual(auction(start + [["Available 100", "Sold 300"] + later.dropFirst(2)]).poolCount, 143)
    }

    func testPacksMissedAreNotABigPrize() {
        let packs = ["Available 50", "Sold 350", "Gem 6 Pack", "50 left. Probability: 100%, $3.99 shipping"]
        XCTAssertEqual(auction([card(50, "Bid $1"), packs, card(49, "Bid $1")]).warnings.filter { $0.contains("missed") }, [])
    }

    /// The phone reported rows with the shape "# left. Probability: #.##%", so the shipping was read apart from them or not at all.
    func testShippingReadOnItsOwnLine() {
        func read(_ lines: [String]) -> PrizeList {
            var list = PrizeList()
            list.read(["Available 437", "Sold 63"] + lines)
            return list
        }
        let a = "128 left. Probability: 29.29%", b = "10 left. Probability: 2.28%,"
        for lines in [["Gem V4 Pack", a, "$3.99 shipping", "Night 30th Celebration UPC", b, "$7.74 shipping"],
                      ["Gem V4 Pack", "$3.99 shipping", a, "Night 30th Celebration UPC", "$7.74 shipping", b]] {
            let list = read(lines)
            XCTAssertEqual(list.prizes.map(\.title), ["Gem V4 Pack", "Night 30th Celebration UPC"])
            XCTAssertEqual(list.prizes.map(\.shipping), [3.99, 7.74])
            XCTAssertTrue(list.check.summary.contains("unreadable 0"))
        }
        let none = read(["Gem V4 Pack", a, "Eevee 188/167", "1 left. Probability: 0.22%, Free shipping"])
        XCTAssertEqual(none.prizes.map(\.title), ["Eevee 188/167"])  // not assumed to be free
        XCTAssertTrue(none.check.summary.contains("unreadable 1"))
    }

    func testDamagedBoxesStartFromTheGoodPrice() {
        let c = Self.catalog, mint = c.match("Chaos Rising ETB")
        for (words, off) in [("(DAMAGED)", 15.0), ("(SLIGHT CORNER D", 10), ("(corner ding)", 10), ("(crushed)", 15)] {
            let m = c.match("Chaos Rising ETB \(words)")
            XCTAssertEqual(m.names, mint.names)
            XCTAssertEqual(m.status, .matched)
            XCTAssertEqual(m.price, mint.price * (100 - off) / 100, accuracy: 0.01)
        }
        XCTAssertEqual(c.match("Opened Chaos Rising ETB").status, .check)
        XCTAssertTrue(c.match("HALF CASE OF SEALED HEAT WAVE KR - 450").why.contains("450 packs"))
        XCTAssertTrue(c.match("151 POSTER COLLECTION (WONKY TOP LID").why.contains("wonky top lid"))
        XCTAssertFalse(c.match("PRISMATIC SP COLLECTION").why.contains("taken to mean"))
    }

    // MARK: - Recent spins

    /// 100 prizes left: 10 boxes worth more than a bid costs, and 90 packs worth about $2.
    func spins(left boxes: Int, _ packs: Int, won: [String], more: [[String]] = []) -> Auction {
        let n = boxes + packs
        func row(_ title: String, _ k: Int) -> [String] {
            k == 0 ? [] : [title, "\(k) left. Probability: \(String(format: "%.2f", Double(k * 10000 / n) / 100))%, $4.00 shipping"]
        }
        let list = ["Available \(n)", "Sold \(400 - n)"] + row("30th Celebration ETB", boxes) + row("Gem 6 Pack", packs)
        let tab = ["Available \(n)", "Sold \(400 - n)"] + won.flatMap { [$0, "$20.00", "ab******"] }
        return auction([card(n, "Bid $20"), list, tab] + more)
    }

    func testDudsRaiseTheOddsOnlyBecauseTheyAreGone() throws {
        let a = spins(left: 10, 90, won: Array(repeating: "Gem 6 Pack", count: 25))
        let r = try XCTUnwrap(a.recent)
        XCTAssertEqual(r.count, 20)
        XCTAssertEqual(r.chanceBefore, 10 / 120, accuracy: 1e-9)
        XCTAssertEqual(r.chanceNow, 0.1, accuracy: 1e-9)
        XCTAssertGreaterThan(r.change, 0)
        XCTAssertTrue(r.line.hasPrefix("Last 20 spins: no good prizes. Value back up "))
        // The streak does not touch the rating: the same prizes left rate the same whatever was won.
        let b = spins(left: 10, 90, won: Array(repeating: "30th Celebration ETB", count: 25))
        XCTAssertEqual(a.rating, b.rating)
        XCTAssertLessThan(b.recent!.change, 0)
        XCTAssertLessThan(b.recent!.chanceNow, b.recent!.chanceBefore)
        XCTAssertTrue(b.recent!.line.hasPrefix("Last 20 spins: 20 good prizes. Value back down "))
    }

    func testRecentSpinsFollowTheWinnerCard() {
        let won = [["someone won!", "Winning bid $20. See surprise now!"], ["30th Celebration ETB", "someone here's your instant surp..."], card(99, "Bid $20")]
        let start = Array(repeating: "Gem 6 Pack", count: 6)
        let a = spins(left: 10, 90, won: start, more: won)
        XCTAssertEqual(a.recent?.count, 7)
        XCTAssertEqual(a.recent?.good, ["30th Celebration ETB"])
        XCTAssertLessThan(a.recent!.change, 0)
        // The Sold tab then shows the same win, and it is not counted twice.
        let tab = ["Available 99", "Sold 301", "30th Celebration E…", "$20.00", "ab******", "Gem 6 Pack", "$20.00", "ab******"]
        let b = spins(left: 10, 90, won: start, more: won + [tab])
        XCTAssertEqual(b.recent?.count, 7)
        XCTAssertEqual(b.poolCount, 99)
    }

    func testRecentSpinsNeedToBeKnown() {
        let packs = Array(repeating: "Gem 6 Pack", count: 6)
        XCTAssertNil(spins(left: 10, 90, won: Array(packs.prefix(4))).recent)  // too few
        XCTAssertNil(spins(left: 10, 90, won: packs, more: [card(98, "Bid $20")]).recent)  // sales missed
        XCTAssertNil(spins(left: 10, 90, won: packs + ["Zorvex Singles Pack"]).recent)  // no price
    }

    // MARK: - Noticing another auction

    /// Another seller's list of the same size, with fewer prizes left than `list`.
    let other = [
        "Available 140", "Sold 260",
        "3X CHAOS RISING BOOSTER PACKS", "60 left. Probability: 42.85%, $7.99 shipping",
        "3X PITCH BLACK BOOSTER PACKS", "50 left. Probability: 35.71%, $7.99 shipping",
        "SERIES 1 FIRST PARTNER BOX", "20 left. Probability: 14.28%, $7.99 shipping",
        "ASCENDED HEROES ELITE TRAINER BOX…", "10 left. Probability: 7.14%, $7.99 shipping"]
    func card(_ left: Int, item: String, _ chance: String, total: Int = 400) -> [String] {
        ["LIVE auction $60 Starting bid", "Surprise item · 💎💎\(item) (\(chance)% chance)", "\(left)/\(total) left", "Bid $60"]
    }
    /// The card names a prize for about four seconds, or 20 frames.
    func cards(_ left: Int, _ items: [(String, String)], total: Int = 400) -> [[String]] {
        items.flatMap { Array(repeating: card(left, item: $0.0, $0.1, total: total), count: 20) }
    }
    var mine: [(String, String)] { [("Pikachu173/165", "0.69"), ("Zorvex Singles Pack", "45.45"), ("Chasing Glory Tog…", "24.47"), ("Gem 6 Pack", "21.67")] }
    var theirs: [(String, String)] { [("3X CHAOS RISIN…", "42.85"), ("3X PITCH BLAC…", "35.71"), ("SERIES 1 FIRS…", "14.28")] }

    func testPrizesOnTheCardShowAnotherAuction() {
        let start = [card(143, "Bid $1"), list, sold]
        XCTAssertEqual(auction(start + cards(140, [theirs[0]])).poolCount, 143)  // one odd title may be a misread
        let a = auction(start + cards(140, theirs))
        XCTAssertTrue(a.isNew && a.pool.isEmpty && a.closes.isEmpty)
        XCTAssertNil(a.rating)
        XCTAssertEqual(a.bid, 60)
        XCTAssertEqual(a.left, 140)
        XCTAssertEqual(a.list.check.restarts, 1)
        let b = auction(start + cards(140, theirs) + [other, card(140, "Bid $60")])
        XCTAssertFalse(b.isNew)
        XCTAssertEqual(b.poolCount, 140)
        XCTAssertEqual(b.rating?.sales, 0)  // no bids from the old auction
    }

    func testTheSameAuctionIsKept() {
        let start = [card(143, "Bid $1"), list, sold]
        for left in [143, 142, 135] {
            let a = auction(start + cards(left, mine + mine))
            XCTAssertFalse(a.isNew)
            XCTAssertEqual(a.closes.count, 4)
        }
        // One title the list has wrong, coming back again and again between the others.
        let odd = ("Cramorant V", "0.69")
        XCTAssertEqual(auction(start + cards(143, [mine[0], odd, mine[1], odd, mine[2], odd, odd])).list.check.restarts, 0)
        // Text caught while it changes is different in every frame.
        let blurred = (0..<30).map { card(143, item: "xq\($0 * 7919)zw\($0)", "0.69") }
        XCTAssertEqual(auction(start + blurred).list.check.restarts, 0)
        XCTAssertEqual(auction(start + Array(repeating: ["743/400 left"], count: 9)).poolCount, 143)  // can't be right
        XCTAssertEqual(auction(start + [["43/400 left"], card(143, "Bid $1")] + cards(143, mine)).list.check.restarts, 0)
    }

    func testAnotherListIsNoticedWithoutTheCard() {
        let start = [card(143, "Bid $1"), list, sold]
        let whole = auction(start + [other])  // complete in one frame
        XCTAssertEqual(whole.poolCount, 140)
        XCTAssertTrue(whole.closes.isEmpty)
        // The same count as before, read a few rows at a time.
        func screen(_ rows: [(String, Int)]) -> [String] {
            ["Available 143", "Sold 257"] + rows.flatMap { ["\($0.0)", "\($0.1) left. Probability: \(String(format: "%.2f", Double($0.1) / 1.43 - 0.005))%, $7.99 shipping"] }
        }
        let rows = [("3X CHAOS RISING BOOSTER PACKS", 63), ("3X PITCH BLACK BOOSTER PACKS", 50), ("SERIES 1 FIRST PARTNER BOX", 20), ("DESTINED RIVALS ELITE TRAINER BOX…", 10)]
        let a = auction(start + [screen(Array(rows[0...1])), screen(Array(rows[0...2])), screen(Array(rows[1...2])), screen(Array(rows[2...3]))])
        XCTAssertEqual(a.poolCount, 143)
        XCTAssertEqual(a.pool.map(\.prize.left), [63, 50, 20, 10])
        XCTAssertTrue(a.closes.isEmpty)
        // Reading the first list again is not another auction.
        XCTAssertEqual(auction(start + [list, list, list, list]).closes.count, 4)
    }

    func testTooManySalesMeanAnotherAuction() {
        var a = auction([card(143, "Bid $1"), list, sold])
        let next = ["60/400 left", "Bid $1"], later = Date().addingTimeInterval(1800)
        for _ in 0..<3 { a.read(next, catalog: Self.catalog, now: later) }
        XCTAssertFalse(a.isNew)  // half an hour away explains 83 sales
        XCTAssertEqual(a.missed, 83)
        XCTAssertTrue(auction([card(143, "Bid $1"), list, sold, next, next, next]).isNew)
    }

    func testGoingBackBringsTheOldListBack() {
        let start = [card(143, "Bid $1"), list, sold]
        let away = cards(300, theirs, total: 500)
        XCTAssertTrue(auction(start + away).isNew)
        let a = auction(start + away + cards(141, mine))
        XCTAssertFalse(a.isNew)
        XCTAssertEqual(a.closes.count, 4)
        XCTAssertEqual(a.missed, 2)
        XCTAssertEqual(a.list.check.returns, 1)
        XCTAssertEqual(a.bid, 60)
        // Another auction of that size is not taken for the old one.
        XCTAssertTrue(auction(start + away + cards(140, theirs)).isNew)
        // Back and forth between two auctions that were both read.
        let both = auction(start + cards(140, theirs) + [other] + cards(143, mine) + cards(140, theirs))
        XCTAssertEqual(both.poolCount, 140)
        XCTAssertEqual(both.list.check.returns, 2)
    }

    func testTaxStaysAfterASwitch() {
        var a = Auction()
        a.tax = 0.09
        for lines in [card(143, "Bid $1"), list, sold] + cards(140, theirs) { a.read(lines, catalog: Self.catalog) }
        XCTAssertTrue(a.isNew)
        XCTAssertEqual(a.tax, 0.09)
    }

    func testOneMisreadCountKeepsTheList() {
        let a = auction([card(143, "Bid $1"), list, ["743/400 left", "Bid $1"], card(143, "Bid $1"), ["743/400 left", "Bid $1"]])
        XCTAssertEqual(a.poolCount, 143)
        XCTAssertEqual(a.missed, 0)
    }

    /// A made-up layout, to check that a list which can't be read is reported. Not seen on TikTok.
    func testUnreadableListIsReported() {
        let odd = ["Available 143", "Sold 257", "Pikachu173/165", "1 left. Probability: 0.69%, Free delivery by someone"]
        XCTAssertNil(auction([odd]).listProblem)  // it may still be loading
        let a = auction(Array(repeating: odd, count: 6) + [card(143, "Bid $18")])
        XCTAssertTrue(a.listProblem!.contains("rows look different"))
        XCTAssertTrue(a.list.check.summary.contains("unreadable 6"))
        XCTAssertEqual(a.list.check.shape, "# left. Probability: #.##%, Free xxxxxxxx xx xxxxxxx")
        XCTAssertFalse(a.list.check.summary.contains("Pikachu"))
        XCTAssertNil(auction(Array(repeating: odd, count: 6) + [list]).listProblem)
    }

    func testKoreanPacksAndLookAlikeLetters() {
        let c = Self.catalog
        let half = c.match("HALF CASE OF INFERNO X -400 (KR)PACKS")
        XCTAssertEqual(half.names, ["Inferno X Booster Pack (Korean Inferno X)"])
        XCTAssertTrue(half.low > 480 && half.high < 645)
        XCTAssertEqual(c.match("MEGA SYMPHONY KR PACK").names, ["Mega Symphonia Booster Pack (Korean Mega Symphonia)"])
        XCTAssertEqual(c.match("Korean Chaos Rising Booster Box").status, .unknown)
        XCTAssertEqual(c.match("З0ТH Celebration ETB").names, c.match("30th Celebration ETB").names)
        XCTAssertEqual(c.match("PRISMATIC SP COLLECTION").names, c.match("Prismatic Evolutions SPC").names)
    }

    /// From a real auction. An early version rejected every row, because it expected a dollar amount.
    func testFreeShippingIsRead() throws {
        let screen = ["CATCHING HOLIDAY WINS!", "Bid for a chance to spin the wheel and get one of", "the available items. Learn more",
            "Available 382", "Sold 118",
            "HALF CASE OF INFERNO X -400 (KR)PACKS", "2 left. Probability: 0.52%, Free shipping",
            "(ETB) DESTINED RIVALS", "3 left. Probability: 0.78%, Free shipping",
            "(ETB) PERFECT ORDER (SLIGHT TEAR))", "3 left. Probability: 0.78%, Free shipping",
            "(ETB) PRISMATIC (SMALL TEAR)", "2 left. Probability: 0.52%, Free shipping",
            "(ETB) PHANTASMAL FLAMES (SLIGHT TEAR))", "5 left. Probability: 1.30%, Free shipping",
            "(ETB) ASCENDED HEROES (SMALL TEAR))", "2 left. Probability: 0.52%, Free shipping"]
        let a = auction(Array(repeating: screen, count: 6))
        XCTAssertNil(a.listProblem)
        XCTAssertEqual(a.list.prizes.map(\.left), [2, 3, 3, 2, 5, 2])
        XCTAssertEqual(Set(a.list.prizes.map(\.shipping)), [0])
        XCTAssertEqual(a.list.available, 382)
        let small = screen.map { $0.replacingOccurrences(of: "Available 382", with: "Available 17") }.map { line -> String in
            guard let n = line.first.flatMap({ Int(String($0)) }) else { return line }
            return "\(n) left. Probability: \(String(format: "%.2f", 100 * Double(n) / 17 - 0.005))%, Free shipping"
        }
        let full = auction([["17/500 left", "Bid $18"], small])
        XCTAssertEqual(full.poolCount, 17)
        XCTAssertEqual(full.averageShipping, 0)
        XCTAssertEqual(full.rating?.missing, [])
    }

    func testCoveredHeaderIsReported() {
        let a = auction(Array(repeating: Array(list.dropFirst()), count: 5))
        XCTAssertTrue(a.listProblem!.hasPrefix("Move this window"))
        XCTAssertEqual(a.list.check.headless, 5)
    }

    func testSoldTabAndLiveScreenAreNotProblems() {
        let a = auction(Array(repeating: sold, count: 8) + Array(repeating: card(143, "Bid $1"), count: 8))
        XCTAssertNil(a.listProblem)
        XCTAssertEqual(a.list.check.sold, 8)
    }

    /// The floating window can sit between a title and its details.
    func testOwnWindowIsNeverATitle() {
        let a = auction([card(143, "Bid $18"), list, sold])
        let r = a.rating!
        var own = [r.headline, r.chance, r.payment, r.limit, r.basis, r.advice, a.doubt] + a.warnings
        own += ["Great to Good. Not sure of 3 of 9 prizes: x", "No surely good bid right now (lowest is $27)", "Bid up to $22",
                "Open the list again and scroll to the end", "Scroll the whole prize list again", "Can't read the prizes",
                "<1% chance of a prize worth $35 or more", "Poor: 61–64¢ back per $1 spent", "Read 12 of 53", "New auction", "Not reading the screen", "Last 20 spins: no good prizes. Value back up 3¢", "2 sales missed, maybe a big prize. Tap Sold and scroll it", "Open Auction Helper and tap Start", "Open the prize list and scroll to the end"]
        for line in own where !line.isEmpty { XCTAssertTrue(PrizeList.isNotTitle(line), line) }
    }

    func testAlmostFullListIsUsedAtTheEnd() {
        let short = list.enumerated().filter { $0.offset != 2 && $0.offset != 3 }.map(\.element)  // Pikachu not read
        XCTAssertTrue(auction([short]).pool.isEmpty)
        XCTAssertEqual(auction([short + ["No more items"]]).poolCount, 142)
    }

    func testKnownListNeedsNoRescanAfterASale() {
        let won = [["Winning bid $11. See surprise now!"], ["Gem 6 Pack", "someone here's your instant surp..."], card(142, "Bid $1")]
        let a = auction([card(143, "Bid $1"), list] + won
            + [["Available 142", "Gem 6 Pack", "30 left. Probability: 21.12%, $6.62 shipping"]])
        XCTAssertFalse(a.list.isComplete)
        XCTAssertTrue(a.isListKnown)
        // TikTok's list says a different pack was sold, so ask for a full scroll.
        let b = auction([card(143, "Bid $1"), list] + won
            + [["Available 142", "Gem 6 Pack", "31 left. Probability: 21.83%, $6.62 shipping"]])
        XCTAssertFalse(b.isListKnown)
    }

    func testNewPricesReplaceOldOnes() throws {
        let c = try Catalog(data: Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../AuctionHelper/prices.json")), today: Self.day)
        let old = c.match("Chaos Rising ETB"), gem = c.match("Gem 4 Pack")
        let id = try XCTUnwrap(c.id(of: "Chaos Rising Elite Trainer Box"))
        c.apply(PriceUpdate(updated: "2020-01-01T00:00:00+0000", prices: [id: [1, 1]]))
        XCTAssertEqual(c.match("Chaos Rising ETB").price, old.price)
        c.apply(PriceUpdate(updated: "2099-01-01T00:00:00+0000", prices: [id: [50, 60]]))
        XCTAssertEqual(c.match("Chaos Rising ETB").price, 55)
        XCTAssertEqual(c.match("Gem 4 Pack").price, gem.price)
        XCTAssertEqual(c.match("Pitch Black ETB").date, "2026-12-22")  // not in the update, so still dated as before
    }

    /// Uses the network, so it only runs when asked: LIVE=1 swift test
    func testDownloadFromTCGCSV() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] != nil)
        let sets = Array(Self.catalog.sets.suffix(3))
        let update = try await PriceUpdate.download(newerThan: "2000", sets: sets)
        XCTAssertGreaterThan(try XCTUnwrap(update).prices.count, 10)
        let none = try await PriceUpdate.download(newerThan: "2999", sets: sets)
        XCTAssertNil(none)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("prices-test/update.json")
        try update!.save(file)
        XCTAssertEqual(PriceUpdate.load(file)?.prices, update!.prices)
    }

    func testTaxIsOnTheBidOnly() throws {
        var a = Auction()
        a.tax = 0.08
        for lines in [["1/10 left", "Bid $40"],
                      ["Available 1", "Chaos Rising ETB", "1 left. Probability: 100%, $5.59 shipping"]] {
            a.read(lines, catalog: Self.catalog)
        }
        let r = try XCTUnwrap(a.rating), worth = Self.catalog.match("Chaos Rising ETB").price
        XCTAssertEqual(worth - r.averageResult, 48.79, accuracy: 0.001)
        XCTAssertEqual(worth / (r.goodUpTo * 1.08 + 5.59), Rating.good, accuracy: 0.001)
    }

    func testAMissingPriceMeansNoFirmRating() throws {
        let a = auction([["10/10 left", "Bid $20"], ["Available 10", "Chasing Glory Pack", "9 left. Probability: 90%, $5.00 shipping",
                                                      "Zzyzx Qwrt", "1 left. Probability: 10%, $5.00 shipping"]])
        XCTAssertEqual(a.unpricedCount, 1)
        XCTAssertEqual(a.averageShipping, 5)
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.headline, "Unknown: Zzyzx Qwrt has no price")
        XCTAssertEqual(r.chance, "0–10% chance of a prize worth $25 or more")
        XCTAssertEqual(a.warnings.first, r.advice)
        XCTAssertTrue(r.money.hasPrefix("Average prize at least $1, total cost $25") && r.advice.hasPrefix("Good only if it is"))
    }

    func testSourcesAreNamedAndBigGapsFlagged() throws {
        let bundle = Self.catalog.match("151 Booster Bundle"), coins = Self.catalog.match("Vaporeon Terastal Gathering Coin Set")
        XCTAssertEqual(bundle.source, "TCGplayer market price")
        XCTAssertEqual(bundle.date.count, 10)
        XCTAssertTrue(try XCTUnwrap(bundle.other).source.hasPrefix("eBay sales"))
        XCTAssertEqual(coins.why, "Shop asking prices, few or no sales found")
    }

    func testUnsurePricesGiveARange() throws {
        let a = auction([["10/10 left", "Bid $1"], ["Available 10", "Vaporeon Terastal Gathering Coin Set",
                                                    "10 left. Probability: 100%, $6.00 shipping"]])
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.band, .unsure)
        XCTAssertEqual(r.headline, "Unsure: 83–138¢ back per $1 spent")
        XCTAssertEqual(r.advice, "So-so to Great. No surely good bid right now (lowest is $1)")
        XCTAssertEqual(a.doubt, "Not sure of 10 of 10 prizes: Vaporeon Terastal Gat…")
        let sure = auction([["1/10 left", "Bid $40"], ["Available 1", "Chaos Rising ETB", "1 left. Probability: 100%, $5.59 shipping"]])
        XCTAssertEqual(sure.doubt, "")
        XCTAssertFalse(try XCTUnwrap(sure.rating).headline.contains("–"))
    }

    /// The box is worth more than everything else together, so its price decides the rating.
    func testFifthPhoneAuction() throws {
        let rows = [("Eevee Heros Booster Box JP", 1), ("Astral Radiance Sleeve Pack", 2), ("Obsidian Flames Sleeve Pack", 3),
                    ("Twilight Masquerade Sleeve Pack", 1), ("Chilling Reign Sleeve Pack", 3), ("Destined Rivals Sleeve Pack", 4),
                    ("Evolving Skies Booster Pack", 2), ("Brilliant Stars Sleeve Pack", 1), ("Paldean Fates Tech Sticker Collection", 1),
                    ("2 Pack Blister [Tornadus, Thundurus", 1), ("Unbroken Bonds Sleeve Pack", 1), ("Gem Vol. 6 Pack", 33)]
        let lines = ["Available 53"] + rows.flatMap { title, n in
            [title, "\(n) left. Probability: \(String(format: "%.2f", 100 * Double(n) / 53 - 0.005))%, $\(n == 1 && title.hasPrefix("Eevee") ? "7.74" : "4.29") shipping"]
        }
        var a = Auction()
        a.tax = 0.08
        a.read(["53/400 left", "Bid $28"], catalog: Self.catalog)
        a.read(lines, catalog: Self.catalog)
        XCTAssertEqual(a.poolCount, 53)
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.missing, [])
        XCTAssertEqual(r.headline, "Poor: 60–69¢ back per $1 spent")
        XCTAssertEqual(r.money, "Average prize $21–24, total cost $35")
        XCTAssertEqual(r.advice, "No good bid right now (lowest is $28)")
        XCTAssertTrue(a.doubt.hasPrefix("Poor even if these prices are a bit off: Eevee Heros Booster B"))
        XCTAssertEqual(r.band, .poor)
        XCTAssertEqual(r.cost, 34.595, accuracy: 0.01)
    }

    func testTitlesForOneProductAreNamedOnce() {
        let a = auction([["10/10 left", "Bid $35"], [
            "Available 10", "Gem 4 Booster Pack", "3 left. Probability: 30%, $3.99 shipping",
            "CN Gem 4 Booster Pack", "3 left. Probability: 30%, $3.99 shipping",
            "Prismatic Evolutions SPC", "1 left. Probability: 10%, $7.74 shipping",
            "Exclusive Gem 4 Booster Pack", "3 left. Probability: 30%, $3.99 shipping"]])
        XCTAssertEqual(a.poolCount, 10)
        XCTAssertFalse(a.doubt.contains("more"), a.doubt)
        XCTAssertEqual(a.doubtMatters, a.rating?.band == .unsure)
    }

    func testWindowShowsOnlyWhatMatters() throws {
        var a = Auction()
        a.tax = 0.08
        a.read(["77/400 left", "Bid $35"], catalog: Self.catalog)
        a.read(["Available 77", "Sold 323",
            "Prismatic Evolutions SPC", "1 left. Probability: 1.29%, $7.74 shipping",
            "30th Celebration UPC [Night]", "1 left. Probability: 1.29%, $7.74 shipping",
            "Gem 4 Booster Pack", "14 left. Probability: 18.18%, $3.99 shipping",
            "30th Celebration UPC [Day]", "3 left. Probability: 3.89%, $7.74 shipping",
            "Chaos Rising ETB", "4 left. Probability: 5.19%, $7.74 shipping",
            "Exclusive Chinese Gem 4 Booster Pack", "15 left. Probability: 19.48%, $3.99 shipping",
            "Ascended Heroes Booster Pack", "4 left. Probability: 5.19%, $3.99 shipping",
            "2X Pitch Black Booster Pack", "2 left. Probability: 2.59%, $4.29 shipping",
            "CN Gem 4 Booster Pack", "16 left. Probability: 20.77%, $3.99 shipping",
            "Exclusive Gem 4 Booster Pack", "15 left. Probability: 19.48%, $3.99 shipping",
            "2X Chaos Rising Booster Pack", "2 left. Probability: 2.59%, $4.29 shipping"], catalog: Self.catalog)
        XCTAssertEqual(a.poolCount, 77)
        XCTAssertEqual(a.warnings, ["No past sales read, so this uses the $35 next bid. Open Sold"])
        a.read(["Available 77", "Sold 323"] + [35, 35, 35, 35, 35, 35, 42].flatMap { ["Gem 4 Booster Pack", "$\($0).00", "ab******"] },
               catalog: Self.catalog)
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.sales, 7)
        XCTAssertEqual([r.headline, r.chance, r.limit], ["Poor: 62–66¢ back per $1 spent",
                       "12% chance of a prize worth $42 or more", "No good bid right now (lowest is $35)"])
        XCTAssertEqual(a.warnings, [])  // seven sales, but no close among them would change the rating
        XCTAssertEqual(r.chanceLow, 9.0 / 77, accuracy: 1e-9)
        a.read(["77/400 left", "Bid $1"], catalog: Self.catalog)
        XCTAssertEqual(a.rating?.limit, "Bid up to $22")  // the same auction, if bidding started at $1
    }

    func testSeventhPhoneAuction() throws {
        var a = Auction()
        a.tax = 0.08
        a.read(["69/400 left", "Bid $27"], catalog: Self.catalog)
        a.read(["Available 69", "Sold 331",
            "Ascended Heroes Deluxe P in Collecti", "2 left. Probability: 2.89%, $4.29 shipping",
            "Lucairo VSTAR Premium Collection", "1 left. Probability: 1.44%, $4.29 shipping",
            "1x Gem Booster Pack", "10 left. Probability: 14.49%, $3.99 shipping",
            "Pokemon GO Special Collection", "2 left. Probability: 2.89%, $4.29 shipping",
            "2x Phantasmal Sleeved Packs", "5 left. Probability: 7.24%, $3.99 shipping",
            "30th Mini Tin", "2 left. Probability: 2.89%, $3.99 shipping",
            "Origin Forme Palkia VSTAR Premium C", "1 left. Probability: 1.44%, $4.29 shipping",
            "1x Chinese Booster Pack", "14 left. Probability: 20.28%, $3.99 shipping",
            "151 Alakazam Ex Collection", "1 left. Probability: 1.44%, $4.29 shipping",
            "Glaceon VSTAR Special Collection", "1 left. Probability: 1.44%, $4.29 shipping",
            "2x Twilight Packs", "1 left. Probability: 1.44%, $3.99 shipping",
            "Vaporeon VMAX Premium Collection", "1 left. Probability: 1.44%, $4.29 shipping",
            "1x Random Pack (CN/KR)", "15 left. Probability: 21.73%, $3.99 shipping",
            "Blastoise VMAX Premium Collection", "1 left. Probability: 1.44%, $4.29 shipping",
            "1x Gem Pack", "10 left. Probability: 14.49%, $3.99 shipping",
            "Champion's Path Marnie Premium Coll", "1 left. Probability: 1.44%, $4.29 shipping",
            "Mega Charizard X Tin", "1 left. Probability: 1.44%, $4.29 shipping"], catalog: Self.catalog)
        a.read(["Available 69", "Sold 331"] + [27, 29, 27, 29, 29, 29, 27, 27].flatMap { ["1x Gem Pack", "$\($0).00", "ab******"] },
               catalog: Self.catalog)
        XCTAssertEqual(a.poolCount, 69)
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.missing, [])
        XCTAssertEqual(r.headline, "Unsure: 72–88¢ back per $1 spent")
        XCTAssertEqual(r.payment, "$28 usual close = $34 with tax and shipping")
        XCTAssertTrue(r.chance.hasSuffix("chance of a prize worth $34 or more"), r.chance)
        XCTAssertTrue(a.warnings[0].hasPrefix("Poor to So-so. Not sure of"), a.warnings[0])
        print("SHOW", r.chance, a.warnings, r.limit)
    }

    func testEighthPhoneAuction() throws {
        var a = Auction()
        a.tax = 0.08
        a.read(["129/400 left", "Bid $35"], catalog: Self.catalog)
        a.read(["Available 129",
            "2X Prismatic Evolutions SPC", "2 left. Probability: 1.55%, $7.74 shipping",
            "Prismatic Evolutions SPC", "2 left. Probability: 1.55%, $7.74 shipping",
            "30th Celebration UPC [Night]", "1 left. Probability: 0.77%, $7.74 shipping",
            "Gem 4 Booster Pack", "23 left. Probability: 17.82%, $3.99 shipping",
            "30th Celebration UPC [Day] (Imperfec…", "1 left. Probability: 0.77%, $7.74 shipping",
            "Chaos Rising ETB", "4 left. Probability: 3.1%, $7.74 shipping",
            "30th Anniversary ETB", "2 left. Probability: 1.55%, $7.74 shipping",
            "Ascended Heroes Booster Pack", "10 left. Probability: 7.75%, $3.99 shipping",
            "Exclusive Chinese Gem 4 Booster Pack", "21 left. Probability: 16.27%, $3.99 shipping",
            "2X Pitch Black Booster Pack", "5 left. Probability: 3.87%, $4.29 shipping",
            "CN Gem 4 Booster Pack", "24 left. Probability: 18.6%, $3.99 shipping",
            "2X Delta Reign Booster Pack", "7 left. Probability: 5.42%, $4.29 shipping",
            "2X Chaos Rising Booster Pack", "9 left. Probability: 6.97%, $4.29 shipping",
            "Exclusive Gem 4 Booster Pack", "18 left. Probability: 13.95%, $3.99 shipping"], catalog: Self.catalog)
        XCTAssertEqual(a.poolCount, 129)
        let r = try XCTUnwrap(a.rating)
        XCTAssertEqual(r.band, .poor)
        print("SHOW", r.headline, r.chance)
        let flawed = Self.catalog.match("30th Celebration UPC [Day] (Imperfec…"), mint = Self.catalog.match("30th Celebration UPC [Day]")
        XCTAssertEqual(flawed.status, .matched)
        XCTAssertEqual(flawed.price, mint.price * 0.9, accuracy: 0.01)
        XCTAssertTrue(flawed.why.hasPrefix("10% taken off"))
        XCTAssertEqual(Self.catalog.match("30th Anniversary ETB").status, .matched)
    }

    func testOldPricesAreUnsure() throws {
        let late = try Catalog(data: Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../AuctionHelper/prices.json")),
            today: Self.day.addingTimeInterval(86400 * 30))
        XCTAssertEqual(late.match("Chaos Rising ETB").why, "Price is from 2026-12-22")
        XCTAssertEqual(Self.catalog.match("Chaos Rising ETB").status, .matched)
    }

    func testMissedSalesAreNoticed() {
        XCTAssertEqual(auction([card(143, "Bid $1"), list, card(140, "Bid $1")]).missed, 3)
    }

    func testGradedCardsAndLikelyReadings() throws {
        let want = ["MEW 30TH FUR #158": "Mew ex - 158/128", "O MEW EX #232": "Mew ex - 232/091",
                    "SEALED UMBREON EX 30TH UPC PROM": "Umbreon ex - 110", "PSA 1 GOLD STAR MEW #101": "Mew Star",
                    "PSA 1 GOLD STAR VAPOREON # 102": "Vaporeon Star", "PSA 7 MEW EX HOLO #100": "Mew ex (EX Holon Phantoms)",
                    "PSA 10 SYLVEON VMAX #212": "Sylveon VMAX", "PSA 10 ESPEON VMAX #270": "Espeon VMAX"]
        for (title, name) in want {
            let m = Self.catalog.match(title)
            XCTAssert(m.names.first?.hasPrefix(name) == true, "\(title): \(m.names)")
        }
        XCTAssertEqual(Self.catalog.match("PSA 9 GOLD STAR MEW #101").status, .unknown)
    }
}

/// Reading the prize list from the screen. These need no prices.
final class ReadingTests: XCTestCase {
    func testPrizeSeenTwiceIsCountedOnce() {
        var list = PrizeList()
        for lines in phoneScreens { list.read(lines) }
        XCTAssertEqual(list.counted, 250)
        XCTAssertEqual(list.prizes.count, 10)
        XCTAssertTrue(list.isComplete)
    }

    func testStrayMarksAreDropped() {
        XCTAssertEqual(["<30th Celebration UPC [Night]'", ") Gem 4 Booster Pack", "Exclusive Gem 4 Booster Pack(",
                        "💎(2X UPC LOT) 30TH DAY/NIGHT…💎"].map(PrizeList.clean),
                       ["30th Celebration UPC [Night]", "Gem 4 Booster Pack", "Exclusive Gem 4 Booster Pack",
                        "(2X UPC LOT) 30TH DAY/NIGHT…"])
    }

    let phoneScreens = [
        ["Available 250", "Sold 150", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Prismatic Super Premium Collection", "4 left. Probability: 1.6%, $7.74 shipping", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "rrismatic super Fremium conection", "4 left. Probability: 1.6%, $7.74 shipping", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "(NIonI) svin celepration vrc", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping", "2x Perfect Order Pack", "10 left. Probability: 4%, $3.99 shipping", "Gem V.6 Pack", "125 left. Probability: 50%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Flareon lerastal Gatnering Coin set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping", "2x Perfect Order Pack", "10 left. Probability: 4%, $3.99 shipping", "Gem V.6 Pack", "125 left. Probability: 50%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Leateon lerastal Gatnering coin set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping", "2x Perfect Order Pack", "10 left. Probability: 4%, $3.99 shipping", "Gem V.6 Pack", "125 left. Probability: 50%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping"],
        ["Available 250", "Sold 150", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "IIIVII", "4 left. Probability: 1.6%, $7.74 shipping", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "гпsпauс svpei гтепоm cопеcuоn", "4 left. Probability: 1.6%, $7.74 shipping", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Prismatic Super Premium Collection", "4 left. Probability: 1.6%, $7.74 shipping", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "(NIGHT) 30th Celebration UPC", "16 left. Probability: 6.4%, $7.74 shipping", "Sword & Shield Ultra Premium Collection", "5 left. Probability: 2%, $7.74 shipping", "Vaporeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping"],
        ["Available 250", "Sold 150", "Lcarcon rcrastai vauiciну vvnı vct", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping", "2x Perfect Order Pack", "10 left. Probability: 4%, $3.99 shipping", "Gem V.6 Pack", "125 left. Probability: 50%, $3.99 shipping"],
        ["Available 250", "Sold 150", "тоrиоtиı оutiorну cvнi cot", "20 left. Probability: 8%, $3.99 shipping", "Leafeon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "Flareon Terastal Gathering Coin Set", "20 left. Probability: 8%, $3.99 shipping", "151 Magnet Blind Box", "20 left. Probability: 8%, $3.99 shipping", "2x Pitch Black Pack", "10 left. Probability: 4%, $3.99 shipping", "2x Perfect Order Pack", "10 left. Probability: 4%, $3.99 shipping"],
    ]
}
