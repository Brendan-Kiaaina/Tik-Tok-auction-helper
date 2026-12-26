import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Newer market prices for products already in the price list, saved on the phone.
struct PriceUpdate: Codable {
    var updated: String
    var prices: [Int: [Double]]  // product id: [low, high, cheapest for sale if known]

    private static let site = "https://tcgcsv.com"

    /// Downloads prices if the site has newer ones than `current`. TCGCSV updates once a day
    /// and asks for a short pause between requests, so a full update takes a few minutes.
    static func download(newerThan current: String, sets: [String], pause: Double = 0.1,
                         progress: (Double) -> Void = { _ in }) async throws -> PriceUpdate? {
        let updated = String(decoding: try await get("/last-updated.txt"), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard isDate(updated), updated > current else { return nil }
        var prices: [Int: [Double]] = [:]
        for (i, set) in sets.enumerated() {
            try await Task.sleep(nanoseconds: UInt64(pause * 1e9))
            let page = try JSONDecoder().decode(Page.self, from: try await get("/tcgplayer/\(set)/prices"))
            for row in page.results {
                guard let price = row.marketPrice else { continue }
                let old = prices[row.productId] ?? [price, price]
                let listings = Array(old.dropFirst(2)) + [row.lowPrice].compactMap { $0 }.filter { $0 > 0 }
                prices[row.productId] = [min(old[0], price), max(old[1], price)] + [listings.min()].compactMap { $0 }
            }
            progress(Double(i + 1) / Double(sets.count))
        }
        return PriceUpdate(updated: updated, prices: prices)
    }

    static func load(_ file: URL) -> PriceUpdate? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PriceUpdate.self, from: $0) }
    }

    func save(_ file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    private struct Page: Decodable {
        struct Row: Decodable {
            let productId: Int
            let marketPrice, lowPrice: Double?
        }
        let results: [Row]
    }

    /// "2026-12-22T20:05:36+0000". This form sorts by time.
    private static func isDate(_ s: String) -> Bool {
        s.range(of: #"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d"#, options: .regularExpression) != nil
    }

    private static func get(_ path: String) async throws -> Data {
        var request = URLRequest(url: URL(string: site + path)!)
        request.setValue("card-helper/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
