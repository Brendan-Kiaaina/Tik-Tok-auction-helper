import AVFoundation
import AVKit
import SwiftUI

/// Shows a SwiftUI view in a Picture in Picture window that stays above other apps.
final class FloatingWindow: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    @Published private(set) var message = ""
    let source = UIView()  // must be on screen in the app before the window can open
    private var controller: AVPictureInPictureController?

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

    func open() {
        guard let controller, controller.isPictureInPicturePossible else {
            message = "The window is not ready yet. Try again in a second."
            return
        }
        message = ""
        controller.startPictureInPicture()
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
