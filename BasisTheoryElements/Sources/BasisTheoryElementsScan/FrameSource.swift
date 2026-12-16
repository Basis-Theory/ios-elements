import CoreGraphics
import Foundation

enum FrameSourceEvent {
    case running, denied, unavailable, failed, exhausted
}

/// Delivers the recognized lines of each frame on the main queue, with the frame's time.
protocol FrameSource: AnyObject {
    var zoom: CGFloat { get }
    var onZoomChange: ((CGFloat, ClosedRange<CGFloat>) -> Void)? { get set }
    func start(in preview: ScanPreviewView, onLines: @escaping ([String], TimeInterval) -> Void,
               onEvent: @escaping (FrameSourceEvent) -> Void)
    func stop()
    func setZoom(_ factor: CGFloat)
    func focus(at point: CGPoint)
}
