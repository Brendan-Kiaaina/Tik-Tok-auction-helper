import Foundation

/// One row of the prize list. Same rules as engine/parse.py.
struct Prize: Codable, Equatable {
    var title: String
    var left: Int
    var probability: Double
    var shipping: Double

    /// The title without spaces, symbols or emoji.
    var name: String {
        title.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
    var key: String { "\(name)|\(left)" }
}

/// One place in the prize list, with every title read for it.
private struct Slot {
    private(set) var prize: Prize
    private(set) var frames = 0
    private(set) var edge = true  // never seen below the top row
    private var titles: [String: (votes: Int, row: Prize)] = [:]

    init(_ row: Prize, top: Bool) {
        prize = row
        see(row, top: top)
    }

    /// Misreads differ from each other, so the title read most often wins.
    /// The top row can be cut off, so its title counts for less.
    mutating func see(_ row: Prize, top: Bool) {
        frames += 1
        edge = edge && top
        let votes = (titles[row.key]?.votes ?? 0) + (top ? 1 : 3)
        titles[row.key] = (votes, row)
        if row.key == prize.key || votes > (titles[prize.key]?.votes ?? 0) { prize = row }
    }

    mutating func seeAgain() { frames += 1 }
}

/// What was seen of the prize list, to tell a list that was never opened from one that can't be read.
/// Counts only, plus the shape of a rejected row. No titles, names or other text are kept.
struct ListCheck: Equatable {
    enum Problem { case rowsRejected, noRows, noHeader }
    private(set) var headers = 0    // frames that showed "Available N"
    private(set) var sold = 0       // of those, frames that showed the Sold tab
    private(set) var good = 0       // frames with at least one row read
    private(set) var accepted = 0   // rows, over all frames
    private(set) var unreadable = 0 // rows in a form this app does not know
    private(set) var misfits = 0    // rows whose percentage does not fit the count
    private(set) var headless = 0   // frames with prize rows but no "Available N"
    private(set) var shape = ""     // the last unreadable row, such as "# left. Probability: #%, xxxx shipping"
    var restarts = 0                // times another auction seemed to start
    var returns = 0                 // times an earlier auction came back
    var lastRestart = ""            // the sign that showed another auction
    /// Stays until rows are read again, so it is still there after the list is closed.
    private(set) var problem: Problem?
    private var streak = 0

    static let rowLike = #/\bleft\b.*%|\bprob\w*\W+[\d.<]/#.ignoresCase()
    private static let soldRow = #/\$\s*[\d,]+\.\d\d\s*$/#

    mutating func note(header: Bool, lines: [String], accepted new: Int, misfits wrong: Int, unreadable bad: [String]) {
        let isSold = header && new == 0 && wrong == 0 && bad.isEmpty && lines.contains { $0.contains(Self.soldRow) }
        headers += header ? 1 : 0
        sold += isSold ? 1 : 0
        good += new > 0 ? 1 : 0
        accepted += new
        misfits += wrong
        unreadable += bad.count
        if let last = bad.last { shape = Self.mask(last) }
        let hasRows = new + wrong + bad.count > 0
        headless += !header && hasRows ? 1 : 0

        var now: Problem?
        if !header, hasRows { now = .noHeader } else if header, new == 0, !isSold { now = hasRows ? .rowsRejected : .noRows }
        if header, new > 0 {
            streak = 0
            problem = nil
        } else if let now {
            streak += 1  // a list takes a moment to load, so one bad frame says nothing
            if streak >= 5 { problem = now }
        } else {
            streak = 0
        }
    }

    /// Keeps the layout and hides the rest: digits become #, and unknown words become x.
    static func mask(_ line: String) -> String {
        let known: Set = ["left", "probability", "prob", "chance", "shipping", "ship", "free", "available", "sold", "out", "of"]
        return line.split(separator: " ").map { word in
            let letters = word.lowercased().filter(\.isLetter)
            let isKnown = known.contains(letters)
            return String(word.map { $0.isNumber ? "#" : $0.isLetter && !isKnown ? "x" : $0 })
        }.joined(separator: " ")
    }

    var summary: String {
        "List check: header seen in \(headers) frames (\(sold) on the Sold tab), prizes read in \(good), "
            + "rows accepted \(accepted), unreadable \(unreadable), not fitting the count \(misfits), "
            + "frames with prizes but no header \(headless), restarts \(restarts)\(lastRestart.isEmpty ? "" : " (\(lastRestart))"), returns \(returns)"
            + (shape.isEmpty ? "" : ", last unreadable row: \(shape)")
    }
}

/// The whole prize list, built from the few rows each frame shows.
/// Rows are lined up with the list in order, so a prize seen again is counted once.
struct PrizeList {
    private(set) var prizes: [Prize] = []
    private(set) var available: Int?
    private(set) var seen: [Prize] = []  // the rows in the last frame that had any
    var check = ListCheck()

    private var slots: [Slot] = []
    private var last: [Prize] = []
    private var waiting: [Prize] = []
    private var together: [String: Int] = [:]  // most copies of a row seen in one frame

    var counted: Int { prizes.reduce(0) { $0 + $1.left } }
    var isComplete: Bool { available != nil && counted == available }

    private static let detail = #/([\dOlI,]+)\s*[a-z]{3,5}\W+Prob\w*\W+([\d.,]+(?:\s\d\d)?)\s*%\W*(?:([\d.,]+)|free)\s*ship/#.ignoresCase()
    private static let availableCount = #/Available\s+([\d,]+)/#.ignoresCase()
    // Text around the list, and every line of this app's own window, which is on the screen too.
    private static let notTitle = #/^(available|sold \d|bid for a chance|the available|no more items|learn more|next bid|(great|good|so-so|poor|unsure|unknown|unclear):|(great|good|so-so|poor) (to|even)\b|[<\d–-]+% chance|\$\d+ (usual|next)|bid up to|no (surely )?good bid|no past sales|not sure of|good only|open (the|it)|then scroll|read \d+ of|keep scrolling|new auction|not reading|open auction|scroll the|whole list read|now tap|tap sold|reopen|\d+ sales? missed|last \d+ spins|usual close|uses the|can.?t read|move this window|costs \$|worth \$)/#.ignoresCase()

    static func isNotTitle(_ line: String) -> Bool { line.contains(notTitle) }

    /// `lines` runs from the top of the screen to the bottom. Returns whether it showed prize rows.
    @discardableResult
    mutating func read(_ lines: [String]) -> Bool {
        guard let start = lines.firstIndex(where: { $0.contains(Self.availableCount) }),
              let m = lines[start].firstMatch(of: Self.availableCount),
              let count = Self.number(m.1) else {
            check.note(header: false, lines: lines, accepted: 0, misfits: 0, unreadable: lines.filter { $0.contains(ListCheck.rowLike) })
            return false
        }
        let below = Self.joined(Array(lines[(start + 1)...]))
        let found = Self.rows(below)
        // A misread number does not fit its own percentage.
        let rows = found.filter { abs(100 * Double($0.left) / Double(count) - $0.probability) < 0.06 }
        check.note(header: true, lines: below, accepted: rows.count, misfits: found.count - rows.count,
                   unreadable: below.filter { $0.contains(ListCheck.rowLike) && !$0.contains(Self.detail) })
        guard !rows.isEmpty else { return false }
        seen = rows
        if count != available {  // a sale happened, or this is another auction
            available = count
            slots = []
            last = []
            waiting = []
            together = [:]
        }
        add(rows)
        prizes = best(within: count)
        return true
    }

    private static let half = #/\bprob\w*\W+[\d.,]+\s*%\W*$/#.ignoresCase()
    private static let shippingOnly = #/^\W*(?:[\d.,]+|free)\s*ship/#.ignoresCase()

    /// Puts a row's details back on one line when the shipping was read apart from the rest, just before or after it.
    /// Without any shipping text the row stays rejected: it is never assumed to be free.
    static func joined(_ lines: [String]) -> [String] {
        var out: [String] = [], i = 0, spare: String?
        while i < lines.count {
            let line = lines[i]
            i += 1
            if line.contains(shippingOnly) {
                spare = line  // never a title
                continue
            }
            if line.contains(half) {
                if i < lines.count, lines[i].contains(shippingOnly) {
                    out.append(line + ", " + lines[i])
                    i += 1
                } else {
                    out.append(spare.map { line + ", " + $0 } ?? line)
                }
            } else {
                out.append(line)
            }
            spare = nil
        }
        return out
    }

    private static func rows(_ lines: [String]) -> [Prize] {
        var out: [Prize] = []
        var title: String?
        for line in lines {
            if let m = line.firstMatch(of: detail) {
                if let t = title, let left = number(m.1),
                   let probability = Double(m.2.replacing(#/[,\s]/#, with: ".")),
                   let shipping = m.3.map({ Double($0.replacingOccurrences(of: ",", with: ".")) }) ?? 0 {  // free
                    out.append(Prize(title: t, left: left, probability: probability, shipping: shipping))
                }
                title = nil
            } else if line.filter(\.isLetter).count >= 2, !line.contains(notTitle) {
                title = clean(line)
            }
        }
        return out
    }

    /// Drops emoji, separators and stray marks around a title.
    static func clean(_ line: String) -> String {
        let start = line.firstIndex { $0.isLetter || $0.isNumber || $0 == "(" || $0 == "[" } ?? line.startIndex
        let end = line.lastIndex { $0.isLetter || $0.isNumber || ")]…".contains($0) } ?? line.startIndex
        guard start <= end else { return line }
        return String(line[start...end])
    }

    private mutating func add(_ rows: [Prize]) {
        if rows == last {  // not scrolling: the titles have had their vote
            let keys = Set(rows.map(\.key))
            for i in slots.indices where keys.contains(slots[i].prize.key) { slots[i].seeAgain() }
            if waiting.isEmpty { return }
        }
        last = rows
        for (key, same) in Dictionary(grouping: rows, by: \.key) {
            together[key] = max(together[key] ?? 0, same.count)
        }
        if slots.isEmpty {
            slots = rows.enumerated().map { Slot($1, top: $0 == 0) }
            return
        }
        let pairs = lineUp(rows)
        if pairs.contains(where: { slots[$1].prize.key == rows[$0].key }) {
            waiting = []
            merge(rows, pairs)
        } else {
            jump(rows)
        }
    }

    /// Best in-order matching of rows to slots, as [row index: slot index].
    private func lineUp(_ rows: [Prize]) -> [Int: Int] {
        let known = Set(slots.map(\.prize.key))
        let score = rows.enumerated().map { i, row in
            slots.map { Self.match(row, $0.prize, cut: !known.contains(row.key) && (i == 0 || $0.edge)) }
        }
        var best = Array(repeating: Array(repeating: 0.0, count: slots.count + 1), count: rows.count + 1)
        for i in rows.indices.reversed() {
            for j in slots.indices.reversed() {
                let paired = score[i][j] > 0 ? best[i + 1][j + 1] + score[i][j] : 0
                best[i][j] = max(best[i + 1][j], best[i][j + 1], paired)
            }
        }
        var pairs: [Int: Int] = [:]
        var i = 0, j = 0
        while i < rows.count, j < slots.count {
            if score[i][j] > 0, best[i][j] == best[i + 1][j + 1] + score[i][j] {
                pairs[i] = j
                i += 1
                j += 1
            } else if best[i][j] == best[i][j + 1] {
                j += 1
            } else {
                i += 1
            }
        }
        return pairs
    }

    private static let same = 0.6  // misread titles score above this, unless cut off at the top edge

    private static func match(_ a: Prize, _ b: Prize, cut: Bool) -> Double {
        guard a.left == b.left, a.shipping == b.shipping else { return 0 }
        let s = similarity(a.name, b.name)
        if s >= same { return s * s * s }  // cubed, so exact titles win
        return cut ? 0.01 : 0  // one of the titles may be cut off
    }

    private mutating func merge(_ rows: [Prize], _ pairs: [Int: Int]) {
        let end = (pairs.values.max() ?? slots.count - 1) + 1
        let lastPaired = pairs.keys.max() ?? -1
        var place = end
        for i in rows.indices.reversed() {  // from the bottom, so positions stay valid
            if let slot = pairs[i] {
                place = slot
                if i > 0 || Self.similarity(rows[i].name, slots[slot].prize.name) >= Self.same {
                    slots[slot].see(rows[i], top: i == 0)
                }
            } else {
                if i > lastPaired { place = end }
                slots.insert(Slot(rows[i], top: i == 0), at: place)
            }
        }
    }

    /// Nothing here is known yet. Add it once two frames agree on a title.
    private mutating func jump(_ rows: [Prize]) {
        let seen = Set(waiting.map(\.key))
        waiting = Array(rows.dropFirst())  // the top title may be cut off
        if waiting.contains(where: { seen.contains($0.key) }) {
            slots += waiting.map { Slot($0, top: false) }
            waiting = []
        }
    }

    /// Every prize read, never more than TikTok's own total.
    /// If there are too many, keep the most-seen prizes that add up to the most.
    private func best(within total: Int) -> [Prize] {
        var kept: [String: Int] = [:]
        let sure = slots.filter {  // the same title twice is one prize, unless both were on screen at once
            kept[$0.prize.key, default: 0] += 1
            return kept[$0.prize.key]! <= max(1, together[$0.prize.key] ?? 0)
        }
        if sure.reduce(0, { $0 + $1.prize.left }) <= total { return sure.map(\.prize) }
        var best: [Int: (seen: Int, chosen: [Int])] = [0: (0, [])]  // keyed by prizes left
        for (i, slot) in sure.enumerated() {
            for (sum, choice) in best {
                let new = sum + slot.prize.left, seen = choice.seen + slot.frames
                if new <= total, seen > best[new]?.seen ?? -1 { best[new] = (seen, choice.chosen + [i]) }
            }
        }
        return (best.max { $0.key < $1.key }?.value.chosen ?? []).map { sure[$0].prize }
    }

    /// 1 for equal strings, 0 for nothing in common (edit distance).
    static func similarity(_ first: String, _ second: String) -> Double {
        if first == second { return 1 }
        let a = Array(first.utf8), b = Array(second.utf8)
        var row = Array(0...b.count)
        for i in a.indices {
            var last = row[0]
            row[0] = i + 1
            for j in b.indices {
                let above = row[j + 1]
                row[j + 1] = min(above + 1, row[j] + 1, last + (a[i] == b[j] ? 0 : 1))
                last = above
            }
        }
        return 1 - Double(row[b.count]) / Double(max(a.count, b.count, 1))
    }

    private static func number(_ s: Substring) -> Int? {
        Int(s.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "O", with: "0")
            .replacingOccurrences(of: "l", with: "1")
            .replacingOccurrences(of: "I", with: "1"))
    }
}
