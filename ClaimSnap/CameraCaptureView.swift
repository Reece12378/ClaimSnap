import SwiftUI
import AVFoundation

struct CameraCaptureView: View {
    let onCapture: (Data) -> Void
    let onCancel: () -> Void

    @StateObject private var camera = CameraController()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button("Cancel", action: onCancel)
                        .fontWeight(.semibold)
                        .padding()
                    Spacer()
                    if let message = camera.errorMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.white)
                            .padding()
                    }
                }
                Spacer()
                Button {
                    camera.capturePhoto { data in
                        if let data { onCapture(data) }
                    }
                } label: {
                    Circle()
                        .fill(.white)
                        .frame(width: 72, height: 72)
                        .overlay(Circle().stroke(.gray, lineWidth: 4).padding(5))
                }
                .padding(.bottom, 32)
                .disabled(!camera.isReady)
            }
            .foregroundStyle(.white)
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }
}

@MainActor
final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "claimsnap.camera")
    private var completion: ((Data?) -> Void)?
    @Published var isReady = false
    @Published var errorMessage: String?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    if granted { self?.configureAndRun() }
                    else { self?.errorMessage = "Camera permission is required." }
                }
            }
        default:
            errorMessage = "Enable camera access in Settings to take a receipt photo."
        }
    }

    private func configureAndRun() {
        queue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo

            guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                        for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: camera),
                  self.session.canAddInput(input),
                  self.session.canAddOutput(self.output) else {
                self.session.commitConfiguration()
                Task { @MainActor in self.errorMessage = "Unable to start the camera." }
                return
            }

            self.session.addInput(input)
            self.session.addOutput(self.output)
            self.session.commitConfiguration()
            self.session.startRunning()
            Task { @MainActor in self.isReady = true }
        }
    }

    func capturePhoto(completion: @escaping (Data?) -> Void) {
        self.completion = completion
        let settings = AVCapturePhotoSettings()
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        DispatchQueue.main.async {
            self.completion?(data)
            self.completion = nil
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
    }
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
