import SwiftUI

@main
struct AuctionHelperApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @StateObject private var reader = ScreenReader()
    @StateObject private var window = FloatingWindow()
    @AppStorage("bidTax") private var tax = 0.0
    @AppStorage("showsLimit") private var showsLimit = true

    var body: some View {
        NavigationStack {
            List {
                steps
                status
                details
                prizes
                Section {
                    ShareLink("Share results", item: results)
                    Button("Clear") { reader.clear() }
                    Button("Stop", role: .destructive) {
                        reader.stop()
                        window.close()
                    }
                } footer: {
                    Text("A new auction is noticed by itself. If the window still shows the old one, tap Clear.")
                }
            }
            .navigationTitle("Auction Helper")
            .onAppear {
                window.prepare(Summary(reader: reader))
                reader.setTax(tax)
            }
            .onChange(of: tax) { reader.setTax(tax) }
            .onChange(of: reader.isSharing) { if reader.isSharing { window.open() } }
        }
    }

    private var steps: some View {
        Section("Steps") {
            // Starts sharing the whole screen. The window opens by itself once you allow it.
            Button(startTitle) { reader.isSharing ? window.open() : reader.start() }
                .bold()
                .disabled(reader.isSharing && window.isOpen)
            // The window can only open while this preview is on the screen.
            Summary(reader: reader)
                .frame(height: 130)
                .background(SourceView(view: window.source))
            if !window.message.isEmpty { Text(window.message).foregroundStyle(.red) }
            Text("2. In TikTok, open the prize list and scroll to the end.")
            Text("3. Tap Sold to read past winning bids, then close the list and watch the rating.")
            LabeledContent("Sales tax on the bid, %") {
                TextField("0", value: $tax, format: .number.precision(.fractionLength(0...4)))
                    .keyboardType(.numbersAndPunctuation)  // unlike the number pad, it has a return key
                    .multilineTextAlignment(.trailing)
            }
            Toggle("Show \"Bid up to\" in the window", isOn: $showsLimit)
        }
    }

    private var startTitle: String {
        if !reader.isSharing { return "1. Start" }
        return window.isOpen ? "1. Started. Go to TikTok" : "1. Open the window"
    }

    /// What the floating window leaves out.
    @ViewBuilder private var details: some View {
        if let rating = reader.auction.rating {
            Section("Details") {
                ForEach(summary(rating), id: \.self) { Text($0) }
                if !reader.auction.doubt.isEmpty { Text(reader.auction.doubt) }
                Text("\(reader.auction.poolCount) prizes left")
                if let recent = reader.auction.recent {
                    ForEach(recent.details, id: \.self) { Text($0) }
                } else {
                    Text("To compare the last \(RecentSpins.most) spins, tap Sold and scroll it. Every prize needs a price.")
                }
            }
        }
    }

    private var status: some View {
        Section("Status") {
            LabeledContent("Screen", value: reader.status)
            LabeledContent("Prices from", value: reader.pricesFrom)
            LabeledContent("Frames read", value: "\(reader.framesRead), \(reader.milliseconds) ms each")
        }
    }

    private var prizes: some View {
        Section("Prizes left") {
            ForEach(Array(reader.auction.pool.enumerated()), id: \.offset) { _, row in
                PrizeRow(row: row)
            }
        }
    }

    /// Prizes, prices and winning bids only. No names or other text from the screen are included.
    private var results: String {
        let auction = reader.auction
        let check = auction.differs ? "disagrees with the open list" : "agrees with the open list"
        let counted = auction.list.counted, open = auction.list.available ?? 0
        // Reopening the list starts its count again. The prizes read before are kept.
        let read = auction.isListKnown && counted < open ? "whole list read before, \(counted) of \(open) seen again" : "\(counted) of \(open) read"
        var lines = ["Prizes left: \(auction.poolCount), \(check) (\(read)), "
            + "sales missed: \(auction.missed), frames: \(reader.framesRead), ms per frame: \(reader.milliseconds), prices from \(reader.pricesFrom)"]
        if let rating = auction.rating { lines += summary(rating) }
        if let recent = auction.recent { lines += recent.details }
        if !auction.doubt.isEmpty { lines.append(auction.doubt) }
        lines.append("Sales tax on the bid: \(tax.formatted(.number.precision(.fractionLength(0...4))))%")
        lines.append("Average shipping: \(money(auction.averageShipping)), prizes with no price: \(auction.unpricedCount)")
        lines.append(auction.list.check.summary)
        lines.append("Next bid: \(money(auction.bid ?? 0)), past bids: \(auction.closes.map(money).joined(separator: ", "))")
        lines += auction.pool.map(describe)
        return lines.joined(separator: "\n")
    }
}

/// Each number on its own line, so none can be taken for another.
private func summary(_ rating: Rating) -> [String] {
    let result = "\(rating.averageResult < 0 ? "lose" : "gain") about \(money(abs(rating.averageResult)))"
    let low = money(rating.worthLow), high = money(rating.worthHigh)
    var worth = low == high ? low : "\(low) to \(high)"
    if !rating.missing.isEmpty { worth = "at least \(low)" }
    return [rating.headline, rating.chance, rating.payment, rating.advice, rating.basis,
            "Average prize value: \(worth)",
            "Total cost with tax and shipping, at a \(money(rating.price)) bid: \(money(rating.cost))",
            rating.missing.isEmpty ? "On average you would \(result)" : "Average result: unknown until every prize has a price"]
}

/// One line of the shared results.
private func describe(_ row: PricedPrize) -> String {
    let match = row.match
    let prize = "\(row.prize.left) x \(row.prize.title), \(money(row.prize.shipping)) shipping"
    if match.status == .unknown { return "\(prize): no price. \(match.why)" }
    let range = match.low == match.high ? "" : " (\(money(match.low)) to \(money(match.high)))"
    let name: String = match.names.first ?? ""
    let doubt = match.why.isEmpty ? "" : match.status == .check ? " CHECK: \(match.why)." : " Note: \(match.why)."
    return "\(prize): \(money(match.price))\(range), \(name).\(doubt) [\(sources(match))]"
}

/// "TCGplayer market price, 2026-12-22. eBay sales (PriceCharting): $142.23, 2026-12-22"
private func sources(_ match: PriceMatch) -> String {
    let main = "\(match.source), \(match.date)"
    guard let other = match.other else { return main }
    return "\(main). \(other.source): \(money(other.price)), \(other.date)"
}

private func money(_ x: Double) -> String { x.formatted(.currency(code: "USD")) }

struct PrizeRow: View {
    let row: PricedPrize

    /// An unsure price is shown as a range.
    private var price: String {
        switch row.match.status {
        case .unknown: return "No price"
        case .matched: return money(row.match.price)
        case .check: return row.match.low == row.match.high ? "About \(money(row.match.price))"
            : "\(money(row.match.low)) to \(money(row.match.high))"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("\(row.prize.left) × \(row.prize.title)")
                Spacer()
                Text(price)
                    .bold()
            }
            Text(row.match.names.first ?? row.match.why).font(.caption).foregroundStyle(.secondary)
            if row.match.status != .unknown {
                Text(sources(row.match)).font(.caption).foregroundStyle(.secondary)
            }
            if row.match.status == .check {
                Text("Not sure: \(row.match.why)").font(.caption).foregroundStyle(.orange)
            } else if row.match.status == .matched, !row.match.why.isEmpty {
                Text(row.match.why).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// What the floating window shows.
struct Summary: View {
    @ObservedObject var reader: ScreenReader
    @AppStorage("showsLimit") private var showsLimit = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline).foregroundStyle(color)
            Text(detail).font(.subheadline)
            if showsRating, let rating = auction.rating {
                Text(rating.payment).font(.caption).foregroundStyle(.gray)
                if showsLimit, rating.band != .unknown { Text(rating.limit).font(.caption).foregroundStyle(.gray) }
                ForEach(auction.warnings.prefix(2), id: \.self) {
                    Text($0).font(.caption).foregroundStyle(.orange)
                }
                // Warnings come first when there is no room for both.
                if auction.warnings.count < 2, let recent = auction.recent, recent.change != 0 {
                    Text(recent.line).font(.caption).foregroundStyle(.gray)
                }
            }
        }
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(.black)
    }

    private var auction: Auction { reader.auction }
    /// While the prize list is open and not finished, its progress matters more than the rating.
    private var isScrolling: Bool { auction.isReadingList && !auction.isListKnown }

    private var showsRating: Bool { reader.isSharing && !isScrolling && auction.rating != nil }

    private var title: String {
        if !reader.isSharing { return "Not reading the screen" }  // so an old rating is never taken for a live one
        if isScrolling { return "Read \(auction.list.counted) of \(auction.list.available ?? 0)" }
        if let rating = auction.rating { return rating.headline }
        if !auction.pool.isEmpty { return "Whole list read" }
        if auction.listProblem != nil { return "Can't read the prizes" }
        if let all = auction.list.available { return "Read \(auction.list.counted) of \(all)" }
        if auction.isNew { return "New auction" }
        return "Open the prize list"
    }

    private var detail: String {
        if !reader.isSharing { return "Open Auction Helper and tap Start" }
        if isScrolling { return "Keep scrolling the prize list" }
        if let rating = auction.rating { return rating.chance }
        if !auction.pool.isEmpty { return "Now tap Sold" }
        if let problem = auction.listProblem { return problem }
        if auction.isNew, auction.list.available == nil { return "Open the prize list and scroll to the end" }
        return auction.list.available == nil ? "Then scroll to the end" : "Open the list again and scroll to the end"
    }

    private var color: Color {
        guard reader.isSharing, !isScrolling, let band = auction.rating?.band else { return auction.listProblem == nil ? .white : .orange }
        switch band {
        case .great, .good: return .green
        case .soSo: return .yellow
        case .poor: return .red
        case .unsure, .unknown: return .orange
        }
    }
}
