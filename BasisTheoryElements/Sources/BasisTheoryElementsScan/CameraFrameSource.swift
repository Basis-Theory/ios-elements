import AVFoundation
import UIKit
import Vision

/// The back camera. Frames are recognized on the capture queue; nothing is retained.
final class CameraFrameSource: NSObject, FrameSource, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)?
    private(set) var zoom: CGFloat = 1

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.basistheory.cardscan")
    private var device: AVCaptureDevice?
    private var zoomBase: CGFloat = 1
    private var layer: AVCaptureVideoPreviewLayer?
    private weak var preview: ScanPreviewView?
    private var onLines: (([String], TimeInterval) -> Void)?
    private var onEvent: ((FrameSourceEvent) -> Void)?
    private var stopped = false

    func start(in preview: ScanPreviewView, onLines: @escaping ([String], TimeInterval) -> Void,
               onEvent: @escaping (FrameSourceEvent) -> Void) {
        self.preview = preview
        self.onLines = onLines
        self.onEvent = onEvent
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self, !self.stopped else { return }
                guard granted else { self.onEvent?(.denied); return }
                self.configure()
            }
        }
    }

    func stop() {
        stopped = true
        NotificationCenter.default.removeObserver(self)
        layer?.removeFromSuperlayer()
        layer = nil
        preview?.onLayout = nil
        onLines = nil
        onEvent = nil
        queue.async { [session] in session.stopRunning() }
    }

    func setZoom(_ requested: CGFloat) {
        guard let device = device, (try? device.lockForConfiguration()) != nil else { return }
        let factor = ScanZoom.factor(requested, base: zoomBase, minimum: device.minAvailableVideoZoomFactor,
                                     maximum: device.maxAvailableVideoZoomFactor)
        device.videoZoomFactor = factor
        device.unlockForConfiguration()
        zoom = factor / zoomBase
        onZoomChange?(zoom, zoomRange(of: device))
    }

    func focus(at point: CGPoint) {
        guard let layer = layer else { return }
        focusCamera(at: layer.captureDevicePointConverted(fromLayerPoint: point))
    }

    private func configure() {
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back)
        guard let camera = discovery.devices.first, let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            onEvent?(.unavailable)
            return
        }
        session.addInput(input)
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        let output = AVCaptureVideoDataOutput()
        guard session.canAddOutput(output) else {
            onEvent?(.unavailable)
            return
        }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        device = camera
        configureZoom(of: camera)
        focusCamera(at: CGPoint(x: 0.5, y: 0.5))
        let live = AVCaptureVideoPreviewLayer(session: session)
        live.videoGravity = .resizeAspectFill
        preview?.layer.addSublayer(live)
        layer = live
        preview?.onLayout = { [weak self] in self?.layout() }
        layout()
        NotificationCenter.default.addObserver(self, selector: #selector(cameraFailed),
                                               name: .AVCaptureSessionRuntimeError, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(cameraFailed),
                                               name: .AVCaptureSessionWasInterrupted, object: session)
        queue.async { [weak self, session] in
            session.startRunning()
            DispatchQueue.main.async {
                guard let self = self, !self.stopped else { return }
                self.onEvent?(session.isRunning ? .running : .unavailable)
            }
        }
    }

    // A triple or dual-wide camera starts on the ultra-wide lens; its first switch-over
    // factor is the main lens, 1x in the Camera app.
    private func configureZoom(of camera: AVCaptureDevice) {
        if let factor = camera.virtualDeviceSwitchOverVideoZoomFactors.first {
            zoomBase = CGFloat(factor.doubleValue)
        }
        let limit = camera.maxAvailableVideoZoomFactor / zoomBase
        let wide = camera.constituentDevices.first { $0.deviceType == .builtInWideAngleCamera } ?? camera
        setZoom(ScanZoom.initial(distanceMM: wide.minimumFocusDistance, limit: limit))
    }

    private func zoomRange(of device: AVCaptureDevice) -> ClosedRange<CGFloat> {
        let minimum = max(1, device.minAvailableVideoZoomFactor / zoomBase)
        return minimum...max(minimum, min(2, device.maxAvailableVideoZoomFactor / zoomBase))
    }

    private func layout() {
        guard let preview = preview else { return }
        layer?.frame = preview.bounds
        guard let interface = preview.window?.windowScene?.interfaceOrientation,
              let orientation = AVCaptureVideoOrientation(rawValue: interface.rawValue) else { return }
        layer?.connection?.videoOrientation = orientation
        session.outputs.first?.connection(with: .video)?.videoOrientation = orientation
    }

    private func focusCamera(at point: CGPoint) {
        guard let device = device, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        if device.isFocusModeSupported(.continuousAutoFocus) {
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            device.focusMode = .continuousAutoFocus
        }
        if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposurePointOfInterest = point
            device.exposureMode = .continuousAutoExposure
        }
    }

    @objc private func cameraFailed() {
        DispatchQueue.main.async { [weak self] in self?.onEvent?(.unavailable) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard !stopped, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // The card sits in a 16:9 band across the middle of the portrait frame.
        let band = min(1, CGFloat(CVPixelBufferGetWidth(buffer)) / CGFloat(CVPixelBufferGetHeight(buffer)) * 0.5625)
        let time = ProcessInfo.processInfo.systemUptime
        do {
            let lines = try TextRecognizer.lines(in: VNImageRequestHandler(cvPixelBuffer: buffer), bandHeight: band)
            DispatchQueue.main.async { [weak self] in self?.onLines?(lines, time) }
        } catch {
            DispatchQueue.main.async { [weak self] in self?.onEvent?(.failed) }
        }
    }
}
