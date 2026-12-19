import AVFoundation
import CoreImage
import UIKit

/// One camera frame. `pixelBuffer` is the raw frame (fast, for Vision / Core ML);
/// `image` converts it to a UIImage when you need one.
struct Frame {
    let pixelBuffer: CVPixelBuffer
    let time: Date
    /// Higher is sharper. Measured on the camera's thread, and only for frames handed to the skills.
    var sharpness = 0.0

    var image: UIImage? {
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cg = Frame.context.createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static let context = CIContext()

    /// Mean absolute Laplacian of the green channel on a coarse grid: higher is sharper.
    static func sharpness(of buffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return 0 }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        func green(_ x: Int, _ y: Int) -> Int { Int(base[y * row + x * 4 + 1]) }  // BGRA
        var total = 0, count = 0
        for y in stride(from: 2, to: height - 2, by: 4) {
            for x in stride(from: 2, to: width - 2, by: 4) {
                let laplacian = 4 * green(x, y) - green(x - 2, y) - green(x + 2, y) - green(x, y - 2) - green(x, y + 2)
                total += abs(laplacian)
                count += 1
            }
        }
        return count == 0 ? 0 : Double(total) / Double(count)
    }
}

/// The glasses camera: the phone's back wide camera, portrait.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    /// Called on the main thread, at most `fps` times a second.
    var onFrame: ((Frame) -> Void)?

    private let queue = DispatchQueue(label: "camera")
    private let photoOutput = AVCapturePhotoOutput()
    private let lock = NSLock()
    private var _latest: Frame?
    private var _fps: Double = 0
    private var lastSent = Date.distantPast
    private var photoDelegates: [PhotoDelegate] = []

    var latest: Frame? { lock.withLock { _latest } }
    var fps: Double {
        get { lock.withLock { _fps } }
        set { lock.withLock { _fps = newValue } }
    }

    /// Sets the camera up without turning it on. See `setRunning`.
    func start(onError: @escaping (String) -> Void) {
        queue.async { [self] in
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                DispatchQueue.main.async { onError("No camera (the Simulator has none). Use a real iPhone.") }
                return
            }
            session.beginConfiguration()
            session.sessionPreset = .high
            if session.canAddInput(input) { session.addInput(input) }

            let video = AVCaptureVideoDataOutput()
            video.alwaysDiscardsLateVideoFrames = true
            video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            video.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(video) { session.addOutput(video) }
            if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }

            for connection in [video.connection(with: .video), photoOutput.connection(with: .video)] {
                if let connection, connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90  // portrait
                }
            }
            session.commitConfiguration()
        }
    }

    /// Turns the camera on or off, then says on the main thread whether it is delivering pictures.
    func setRunning(_ on: Bool, done: @escaping (Bool) -> Void = { _ in }) {
        queue.async { [self] in
            if on != session.isRunning { on ? session.startRunning() : session.stopRunning() }
            let running = session.isRunning && !session.inputs.isEmpty
            DispatchQueue.main.async { done(running) }
        }
    }

    /// A still photo, or nil if the camera isn't running (e.g. the app is in the background).
    func capturePhoto() async -> UIImage? {
        guard session.isRunning, photoOutput.connection(with: .video)?.isActive == true else { return nil }
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                let delegate = PhotoDelegate { [weak self] image in
                    continuation.resume(returning: image)
                    self?.queue.async { self?.photoDelegates.removeAll { $0.done } }
                }
                photoDelegates.append(delegate)
                photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var frame = Frame(pixelBuffer: buffer, time: Date())
        lock.withLock { _latest = frame }

        let fps = self.fps
        guard fps > 0, frame.time.timeIntervalSince(lastSent) >= 1 / fps else { return }
        lastSent = frame.time
        frame.sharpness = Frame.sharpness(of: buffer)
        DispatchQueue.main.async { [weak self, frame] in self?.onFrame?(frame) }
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: (UIImage?) -> Void
    private(set) var done = false

    init(completion: @escaping (UIImage?) -> Void) { self.completion = completion }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        done = true
        completion(photo.fileDataRepresentation().flatMap(UIImage.init(data:)))
    }
}
