# Card scanning experiment

Use synthetic test cards only. The library remains on iOS 15. The IntegrationTester host targets 15.6 or newer.

1. Copy IntegrationTester/Env.plist.example to IntegrationTester/Env.plist if absent. The placeholders are enough for scanning. For a test submission replace only btApiKey with a public sandbox key with token creation permission. Never distribute a configured app.
2. Open IntegrationTester/IntegrationTester.xcodeproj and select the IntegrationTester scheme, Debug. Add the launch argument `-scanDemo` in Edit Scheme → Run → Arguments. The existing split-card scene opens with BIN lookup and diagnostic logging disabled for this demo.
3. In the simulator, tap Scan card. Debug simulator builds render shifted synthetic frames directly into the same Vision recognition path. Add `-replayScan` to start automatically after two seconds. On a physical iPhone the SDK asks for rear camera video. Hold the phone upright and center a printed test card with one number row and one expiry row. Cover any security code first.
4. Try cancelling, backgrounding, changing cards and denying permission. The original fields should survive. After two matching reads check the number and date, type a test CVC and submit explicitly. The button uses the existing tokenization API against the test environment. Remove the launch arguments to restore the ordinary sample.

Only three synthetic numbers are eligible. No name or CVC extraction. The SDK uses the accurate Vision mode with language correction off. The live path limits recognition to the central preview and discards late frames. The simulator path uses synthetic images, so it does not establish sensor quality, thermal behavior or permission handling. No gallery, upload API or model download.

The host shares process memory. The app must exclude the entire flow from replay and capture. A crop cannot prevent exposure to the sensor, and ARC does not guarantee memory erasure. Ordinary field events occur in sequence. Two aligned frames cannot prove a printed date belongs to a particular card. Before any real-card use, review lifecycle handling, telemetry, snapshots, accessibility, same-side code exposure and assessor requirements.
