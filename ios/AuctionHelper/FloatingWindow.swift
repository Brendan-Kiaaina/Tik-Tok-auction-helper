import AVFoundation
import AVKit
import SwiftUI

/// Shows a SwiftUI view in a Picture in Picture window that stays above other apps.
final class FloatingWindow: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published private(set) var message = ""
    @Published private(set) var isOpen = false
    let source = UIView()  // must be on screen in the app before the window can open
    private var controller: AVPictureInPictureController?
    private var opening: Task<Void, Never>?

    func prepare(_ content: some View) {
        guard controller == nil else { return }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            message = "This phone does not support Picture in Picture"
            return
        }
        // Mixing keeps TikTok's sound playing.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)

        let window = AVPictureInPictureVideoCallViewController()
        window.preferredContentSize = CGSize(width: 320, height: 130)
        let host = UIHostingController(rootView: content)
        window.addChild(host)
        window.view.addSubview(host.view)
        host.view.frame = window.view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: window)

        let pip = AVPictureInPictureController(contentSource: .init(
            activeVideoCallSourceView: source, contentViewController: window))
        pip.canStartPictureInPictureAutomaticallyFromInline = true
        pip.delegate = self
        controller = pip
    }

    /// Keeps trying for a few seconds, because the app is not active until the sharing sheet has closed.
    /// If you leave for TikTok sooner, iOS opens the window by itself.
    func open() {
        message = ""
        opening?.cancel()
        opening = Task { @MainActor in
            for _ in 0..<12 {
                guard let controller = self.controller, !controller.isPictureInPictureActive else { return }
                if controller.isPictureInPicturePossible, UIApplication.shared.applicationState == .active {
                    controller.startPictureInPicture()
                }
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
            }
            if !self.isOpen, self.message.isEmpty { self.message = "The window did not open. Tap Open the window." }
        }
    }

    func close() {
        opening?.cancel()
        controller?.stopPictureInPicture()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isOpen = true
        message = ""
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isOpen = false
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        message = "Window failed: \(error.localizedDescription)"
    }
}

struct SourceView: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}
