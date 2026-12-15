import SwiftUI
import VisionKit
import AVFoundation
import FTCore

/// VisionKit live text recognition, reporting what is on screen to `onItems` (top 0 … bottom 1).
struct LiveTextScanner: UIViewControllerRepresentable {
    let isPaused: Bool
    let zoom: Double
    let torchOn: Bool
    let onItems: ([RecognizedText]) -> Void
    var onTap: (String) -> Void = { _ in }
    let controller: ScannerController

    static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.text()],
                                                qualityLevel: .balanced,
                                                recognizesMultipleItems: true,
                                                isHighFrameRateTrackingEnabled: false,
                                                isPinchToZoomEnabled: true,
                                                isGuidanceEnabled: false,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        controller.scanner = scanner
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onItems = onItems
        context.coordinator.onTap = onTap
        if isPaused, scanner.isScanning {
            scanner.stopScanning()
        } else if !isPaused, !scanner.isScanning {
            try? scanner.startScanning()
        }
        let clamped = min(max(zoom, scanner.minZoomFactor), scanner.maxZoomFactor)
        if abs(scanner.zoomFactor - clamped) > 0.01 { scanner.zoomFactor = clamped }
        ScannerController.setTorch(torchOn)
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
        ScannerController.setTorch(false)
    }

    func makeCoordinator() -> Coordinator { Coordinator(onItems: onItems, onTap: onTap) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onItems: ([RecognizedText]) -> Void
        var onTap: (String) -> Void

        init(onItems: @escaping ([RecognizedText]) -> Void, onTap: @escaping (String) -> Void) {
            self.onItems = onItems
            self.onTap = onTap
        }

        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .text(let text) = item { onTap(text.transcript) }
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems, in: scanner)
        }

        func dataScanner(_ scanner: DataScannerViewController, didUpdate updated: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems, in: scanner)
        }

        func dataScanner(_ scanner: DataScannerViewController, didRemove removed: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems, in: scanner)
        }

        private func report(_ items: [RecognizedItem], in scanner: DataScannerViewController) {
            let height = max(scanner.view.bounds.height, 1)
            onItems(items.compactMap { item in
                guard case .text(let text) = item else { return nil }
                return RecognizedText(text: text.transcript, top: Double(text.bounds.topLeft.y / height))
            })
        }
    }
}

/// Lets SwiftUI ask the live scanner for a still photo.
@MainActor
final class ScannerController {
    weak var scanner: DataScannerViewController?

    func capturePhoto() async -> UIImage? {
        try? await scanner?.capturePhoto()
    }

    static func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch,
              (device.torchMode == .on) != on, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }
}
