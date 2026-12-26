import CoreMedia
import Foundation
import ScreenCaptureKit
import Vision

/// Reads the screen a few times a second after you approve it, and keeps only auction details.
/// Nothing leaves the phone unless you share the results yourself.
final class ScreenReader: NSObject, ObservableObject {
    @Published private(set) var auction = Auction()
    @Published private(set) var pricesFrom = "Loading prices"
    @Published private(set) var status = "Not sharing yet"
    @Published private(set) var isSharing = false
    @Published private(set) var framesRead = 0
    @Published private(set) var milliseconds = 0

    private let queue = DispatchQueue(label: "screen-reader")
    private var stream: SCStream?
    private var askedForWholeScreen = false
    private var working = Auction()  // only used on `queue`
    private var catalog: Catalog?     // only used on `queue`
    private var lastRead = Date.distantPast  // only used on `queue`

    override init() {
        super.init()
        queue.async {
            guard let url = Bundle.main.url(forResource: "prices", withExtension: "json"),
                  let data = try? Data(contentsOf: url), let catalog = try? Catalog(data: data) else {
                DispatchQueue.main.async { self.pricesFrom = "prices.json is missing" }
                return
            }
            if let saved = PriceUpdate.load(Self.savedPrices) { catalog.apply(saved) }
            self.catalog = catalog
            self.showPriceDate()
            self.refreshPrices(newerThan: catalog.updated, sets: catalog.sets)
        }
    }

    private static let savedPrices = URL.applicationSupportDirectory.appending(path: "price-update.json")

    /// Runs on `queue`.
    private func showPriceDate(_ note: String = "") {
        let date = String((catalog?.updated ?? "").prefix(10)) + note
        DispatchQueue.main.async { self.pricesFrom = date }
    }

    /// Gets today's prices in the background. The saved ones are used until it finishes.
    private func refreshPrices(newerThan current: String, sets: [String]) {
        Task {
            do {
                let update = try await PriceUpdate.download(newerThan: current, sets: sets) { part in
                    self.queue.async { self.showPriceDate(", updating \(Int(part * 100))%") }
                }
                guard let update else { return }
                try? update.save(Self.savedPrices)
                queue.async {
                    self.catalog?.apply(update)
                    self.showPriceDate()
                }
            } catch {
                queue.async { self.showPriceDate(", update failed") }
            }
        }
    }

    /// Sales tax on the bid as a percentage, such as 8.25.
    func setTax(_ percent: Double) {
        queue.async { self.working.tax = min(max(percent, 0), 30) / 100 }
    }

    func start() {
        let picker = SCContentSharingPicker.shared
        picker.add(self)
        picker.isActive = true
        askedForWholeScreen = true
        picker.present(using: .display)  // the whole screen, with no choice of a single app
    }

    func stop() {
        let old = stream
        stream = nil
        SCContentSharingPicker.shared.isActive = false
        status = "Stopped"
        isSharing = false
        Task { try? await old?.stopCapture() }
    }

    func clear() {
        queue.async {
            let tax = self.working.tax
            self.working = Auction()
            self.working.tax = tax
        }
        auction = Auction()
    }

    private func begin(_ filter: SCContentFilter) async {
        try? await stream?.stopCapture()
        let new = SCStream(filter: filter, configuration: SCStreamConfiguration(), delegate: self)
        do {
            try new.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await new.startCapture()
            stream = new
            show("Reading the screen", isSharing: true)
        } catch {
            show("Could not start: \(error.localizedDescription)", isSharing: false)
        }
    }

    private func show(_ text: String, isSharing: Bool? = nil) {
        DispatchQueue.main.async {
            self.status = text
            if let isSharing { self.isSharing = isSharing }
        }
    }

    private func recognize(_ image: CVPixelBuffer) {
        let started = Date()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false  // it would "fix" card names
        try? VNImageRequestHandler(cvPixelBuffer: image).perform([request])
        let lines = (request.results ?? [])
            .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            .compactMap { $0.topCandidates(1).first?.string }
        working.read(lines, catalog: catalog)
        let snapshot = working
        let time = Int(Date().timeIntervalSince(started) * 1000)
        DispatchQueue.main.async {
            self.auction = snapshot
            self.framesRead += 1
            self.milliseconds = time
        }
    }
}

extension ScreenReader: SCStreamOutput, SCStreamDelegate {
    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // iOS has no frame-rate setting, so skip frames here: about 5 reads a second at most.
        guard type == .screen, Date().timeIntervalSince(lastRead) >= 0.2,
              let image = buffer.imageBuffer else { return }
        lastRead = Date()
        recognize(image)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            guard stream === self.stream else { return }  // an older one, already replaced
            self.stream = nil
            self.isSharing = false
            self.status = "Sharing stopped: \(error.localizedDescription) (\((error as NSError).code))"
        }
    }
}

extension ScreenReader: SCContentSharingPickerObserver {
    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        Task { await begin(filter) }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        show("Sharing was cancelled")
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        DispatchQueue.main.async {
            if self.askedForWholeScreen {  // ask the general way instead, which lets you choose
                self.askedForWholeScreen = false
                SCContentSharingPicker.shared.present()
            } else {
                self.status = "Could not ask to share: \(error.localizedDescription)"
            }
        }
    }
}
