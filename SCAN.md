# Card scanning review

Build the IntegrationTester project in Debug with Xcode and select the **CardScan** scheme. Copy IntegrationTester/Env.plist.example to IntegrationTester/Env.plist if it is absent. No key or submission is needed. The sample disables BIN lookup, clears after 30 seconds and clears on backgrounding. Use synthetic cards during review.

- Simulator builds use Apple Vision on generated images. The scheme selects a dark card with two number rows and a stacked date label. Disable -denseScan for a simple card. Choose **Scan inline** for a camera inside the form or **Scan in popup** for the full-screen SDK. For simulator replay, enable -replayScan and optionally -inlineScan. Pass -scanFixture with full, no-cvv, no-expiry, number-only or no-number to omit fields from the simple card.
- On a physical iPhone, sign IntegrationTester with your development team and select the phone as the destination. Add NSCameraUsageDescription in integrating apps. The request starts only after a tap. The preview uses the back camera and adjusts to rotation. On supported phones the scanner uses the multi-camera system for close focus. Tap the card to focus and meter exposure. Pinch or select 1×, 1.5× or 2× to change zoom. Cameras reporting at least 150 mm minimum focus distance on the wide lens start at 1.5× when available.
- Mac Catalyst uses the default camera. Enable the camera entitlement in sandboxed apps. Verify that printed text reads left to right. Try the four orientations of a synthetic card and check all three fields. Use **Rotate camera 90°** if needed. Manual rotation takes priority for the rest of that scan.
- The library targets iOS 15. IntegrationTester requires 15.6 or later. Run UnitTests/ScanZoomTests, UnitTests/CardReadingTests, UnitTests/ScanReadingCaseTests, UnitTests/ScanDeadlineTests and AcceptanceTests/CardScanUITests using the IntegrationTester scheme on a simulator.

## Beta

Card scanning ships as a separate product, `BasisTheoryElementsScan`, so apps that do not scan never link AVFoundation or Vision and need no camera purpose string. Pin an exact beta version in Swift Package Manager and add both products to the app target:

```swift
.package(url: "https://github.com/Basis-Theory/ios-elements", exact: "6.1.0-beta.1")
// target dependencies
.product(name: "BasisTheoryElements", package: "ios-elements"),
.product(name: "BasisTheoryElementsScan", package: "ios-elements"),
```

Then `import BasisTheoryElementsScan` where you call `CardScanner`. Beta versions are never picked by `from:` or `upToNextMinor` ranges. The scanner API can change between betas.

Maintainers publish a beta by running the **Publish Beta** workflow on `master`, naming this branch and a `beta.N` identifier (see [CONTRIBUTING.md](CONTRIBUTING.md#publishing-a-beta)). The version comes from the branch's commits, and the tag, for example `6.1.0-beta.1`, sits on a commit only the tag reaches, so the branch, `master`, the changelog and stable releases do not change.

## Integration

Call on the main thread from a user action. Omit previewIn for full screen. Supply an attached, laid-out UIView for an SDK child controller containing a landscape preview, status and cancel button. Reserve width × 9/16 plus about 180 points for controls. Keep the container mounted until the terminal callback.

```swift
CardScanner.present(from: self, number: number, expiry: expiry, cvc: cvc,
                    previewIn: cameraSlot) { [weak self] status, fields in
    self?.updateScanStatus(status, fields)
}
```

### Host controls

For **Scan inline**, the demo supplies a 16:9 camera slot, its own status label and a cancel button. It displays custom zoom controls on iPhone and a rotate button on Mac Catalyst. Pass a controls instance with the slot to hide the built-in controls. Keep the container attached and provide a visible cancel action. Use one instance per scan and update the UI on the main thread.

```swift
let controls = CardScanner.Controls(initialZoom: 1)
controls.onZoomChange = { [weak self] current, supported in
    self?.updateZoomButtons(current, supported)
}
CardScanner.present(from: self, number: number, expiry: expiry, cvc: cvc,
                    previewIn: cameraSlot, controls: controls) { [weak self] status, fields in
    self?.updateScanStatus(status, fields)
}
// In the host's button actions, call controls.setZoom(1.5) or controls.cancel().
// Mac Catalyst also provides controls.rotate() for clockwise quarter turns.
```

Zoom is relative to the main lens and capped at 2×. Use the reported range to disable unsupported choices. Pinching also updates the callback. The host gets zoom state and scan events only. Omitting controls keeps the standard SDK buttons. Omitting both controls and previewIn opens the SDK popup.

This is a multi-event callback. Expect starting, scanning, progress and one terminal status of filled, partial, cancelled, denied, unavailable, failed or timedOut. partial means the number was read but another field was not seen within 3 seconds of the last new field, or within the detail limit after the first read. timedOut means nothing was read. The only scan metadata is field names (number, expiry, cvc). Continue to use normal Elements change events for validation. Keep submission separate and require review. Speech and UI messages should use field names only.

Vision runs locally with language correction off. The iPhone preview crop or full unmirrored Mac frame is searched for complete or adjacent number rows, labelled or separated dates and brand-sized codes. Each field requires two matching readings within 1.8 seconds. The first phase lasts up to 20 seconds, followed by up to 10 seconds for missing details. The scan ends early with partial when no new field arrives for 3 seconds. Keep the number visible with the details. Enter reverse-side details manually. Confirmed fields may remain after partial capture. An edit interrupts recognition. A replacement clears old dependent values when the new number is confirmed.

The SDK emits no raw scan result. UIKit shares the host process and does not provide browser origin isolation. Do not log fields, capture UI, record sessions or attach production payment credentials. Review app switcher protection and privacy controls before release. Vision segmentation differs from Web OCR. Multiple cards, glare, embossed print or nearby unrelated digits can cause incorrect matches. The simulator cannot establish physical camera quality.

## Isolation review

Committing the first confirmed scan protects the three field instances for their remaining lifetime. This disables the SDK copy action, field mirroring and digit metadata, and clears the inputs on backgrounding. BIN lookup is suppressed for scanned numbers and resumes after clearing for fresh manual input. An inline scan cancels when detached. Mac Catalyst uses a capture-protected display layer. Camera interruption is terminal. A subsequent scan must start from a new user action.

A native SDK runs in the host process. Its callbacks and public field accessors are data-minimizing interfaces, not a security boundary against hostile host code. A host that controls the view hierarchy, keyboard, runtime or camera can observe sensitive content. Keep third-party analytics and recording out of this flow. If untrusted host isolation is mandatory, use a separately controlled payment surface. Verify physical devices and payment data lifecycle before rollout.
