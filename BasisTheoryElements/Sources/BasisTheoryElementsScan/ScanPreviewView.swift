import UIKit

/// Shows the camera. A tap focuses there; a pinch zooms; leaving the window ends an
/// embedded scan.
final class ScanPreviewView: UIView {
    var onDetach: (() -> Void)?
    var onLayout: (() -> Void)?
    var onTap: ((CGPoint) -> Void)?
    var zoom: () -> CGFloat = { 1 }
    var onZoomRequest: ((CGFloat) -> Void)?
    private var pinchStart: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        isUserInteractionEnabled = true
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { onDetach?() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .began { pinchStart = zoom() }
        if gesture.state == .changed { onZoomRequest?(pinchStart * gesture.scale) }
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        onTap?(gesture.location(in: self))
    }
}
