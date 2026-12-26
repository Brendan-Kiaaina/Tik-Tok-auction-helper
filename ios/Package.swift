// swift-tools-version:5.9
// Runs the reading, matching and rating tests on a Mac or Linux without a phone: swift test
import PackageDescription

let package = Package(name: "AuctionCore", platforms: [.macOS(.v13)], targets: [
    .target(name: "AuctionCore", path: "AuctionHelper",
            exclude: ["AuctionHelperApp.swift", "FloatingWindow.swift", "ScreenReader.swift", "prices.json"],
            sources: ["PrizeList.swift", "Catalog.swift", "Auction.swift", "PriceUpdate.swift"]),
    .testTarget(name: "AuctionCoreTests", dependencies: ["AuctionCore"], path: "Tests"),
])
