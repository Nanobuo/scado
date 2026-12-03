import SwiftUI
import Vision
import VisionKit

/// Inquadra un codice a barre oppure la data stampata sulla confezione.
/// Usa lo scanner integrato di iOS (VisionKit): tutto avviene sul telefono.
struct ScannerSheet: View {
    enum Mode { case barcode, date }

    let mode: Mode
    /// Per il codice a barre: il codice; per la data: il giorno trovato (epochDay).
    let onBarcode: (String) -> Void
    let onDate: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var done = false

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    ZStack(alignment: .bottom) {
                        LiveScanner(mode: mode) { text in
                            guard !done else { return }
                            switch mode {
                            case .barcode:
                                done = true
                                onBarcode(text)
                                dismiss()
                            case .date:
                                if let day = DateReader.findDate(in: text) {
                                    done = true
                                    onDate(day)
                                    dismiss()
                                }
                            }
                        }
                        .ignoresSafeArea()
                        Text(mode == .barcode ? "Inquadra il codice a barre" : "Inquadra la data di scadenza")
                            .font(.headline)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.bottom, 40)
                    }
                } else {
                    ContentUnavailableView(
                        "Fotocamera non disponibile",
                        systemImage: "camera.metering.unknown",
                        description: Text("Serve un iPhone con fotocamera e il permesso di usarla (Impostazioni → Scado).")
                    )
                }
            }
            .navigationTitle(mode == .barcode ? "Codice a barre" : "Data di scadenza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            }
        }
    }
}

private struct LiveScanner: UIViewControllerRepresentable {
    let mode: ScannerSheet.Mode
    let onText: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let types: Set<DataScannerViewController.RecognizedDataType> = mode == .barcode
            ? [.barcode(symbologies: [.ean13, .ean8, .upce])]
            : [.text()]
        let vc = DataScannerViewController(
            recognizedDataTypes: types,
            qualityLevel: .accurate,
            recognizesMultipleItems: mode == .date,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        context.coordinator.onText = onText
        if !vc.isScanning { try? vc.startScanning() }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onText: onText) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onText: (String) -> Void
        init(onText: @escaping (String) -> Void) { self.onText = onText }

        private func handle(_ items: [RecognizedItem]) {
            let texts: [String] = items.compactMap { item in
                switch item {
                case .barcode(let code): return code.payloadStringValue
                case .text(let text): return text.transcript
                @unknown default: return nil
                }
            }
            guard !texts.isEmpty else { return }
            onText(texts.joined(separator: "\n"))
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            handle(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            handle(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle([item])
        }
    }
}
