import AVFoundation
import CaltrackCore
import SwiftUI
import VisionKit

struct ScanBarcode: View {
    struct Route: Hashable {}
    private enum Status: Equatable { case waiting, looking, missing, failed(offline: Bool) }

    /// Something in the diary with this barcode. Asked first, so a packet seen before needs no connection.
    let own: (String) -> FoodEntry?
    let found: (OnlineFood) -> Void
    let quickAdd: (_ barcode: String) -> Void
    @Environment(\.openURL) private var openURL
    @State private var code = ""
    @State private var status = Status.waiting
    @State private var allowed: Bool?
    /// False while a food is open on top, so the camera isn't left running.
    @State private var visible = true
    @State private var task: Task<Void, Never>?
    /// The number last looked up. Typing a different one drops that search.
    @State private var asked = ""
    /// Counts barcodes the camera has read, for one tap of feedback each.
    @State private var reads = 0

    var body: some View {
        Form {
            if DataScannerViewController.isSupported {
                Section {
                    switch allowed {
                    case true?:
                        BarcodeCamera(paused: status == .looking || !visible) { read($0) }
                            .frame(height: 260).listRowInsets(EdgeInsets())
                            .accessibilityLabel("Camera").accessibilityHint("Point it at a barcode")
                    case false?:
                        Button("Allow the Camera in Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                    case nil:
                        Color.clear.frame(height: 260)
                    }
                } footer: {
                    if allowed == true { Text("Point the camera at the barcode on the packet.") }
                }
            }
            Section {
                TextField("Barcode Number", text: $code).keyboardType(.numberPad)
                Button("Look Up") { lookUp() }.disabled(code.filter(\.isNumber).count < 8 || status == .looking)
            } footer: {
                Text("The number is printed under the barcode.")
            }
            switch status {
            case .waiting: EmptyView()
            case .looking:
                Section { SearchingRow() }
            case .missing:
                Section {
                    Button("Add It Yourself") { quickAdd(asked) }
                } footer: {
                    Text("Open Food Facts has no calories for \(code). Copy them from the packet once, and scanning it finds them next time.")
                }
            case .failed(let offline):
                Section {
                    FailedRow(offline: offline, retry: lookUp)
                    Button("Add It Yourself") { quickAdd(asked) }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Scan Barcode").navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: reads)
        .onChange(of: code) { if code != asked { stop() } }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            stop()
        }
        .task {
            guard DataScannerViewController.isSupported else { return }
            allowed = await AVCaptureDevice.requestAccess(for: .video)
        }
    }

    private func read(_ new: String) {
        // Coming back from the food with the packet still in view shouldn't open it again.
        guard status != .looking, new != code else { return }
        code = new
        reads += 1
        lookUp()
    }

    private func stop() {
        task?.cancel()
        status = .waiting
    }

    private func lookUp() {
        task?.cancel()
        asked = code
        if let entry = own(code) {
            status = .waiting
            return found(OnlineFood(own: entry))
        }
        status = .looking
        task = Task {
            do {
                #if DEBUG
                try OnlineFoodClient.pretend(.packaged)
                #endif
                let food = try await OnlineFoodClient.app.lookUp(barcode: asked)
                guard !Task.isCancelled else { return }
                if let food {
                    status = .waiting
                    found(food)
                } else {
                    status = .missing
                }
            } catch {
                guard !Task.isCancelled else { return }
                status = .failed(offline: error.isOffline)
            }
        }
    }
}

struct SearchingRow: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Searching").foregroundStyle(.secondary)
        }
    }
}

struct FailedRow: View {
    var offline: Bool
    var retry: () -> Void

    var body: some View {
        LabeledContent {
            Button("Try Again", action: retry)
        } label: {
            Text(offline ? "Needs a connection" : "Didn’t answer").foregroundStyle(.secondary)
        }
    }
}

private struct BarcodeCamera: UIViewControllerRepresentable {
    var paused: Bool
    var read: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.read = read
        guard !paused else { return scanner.stopScanning() }
        // It can only start once it's on screen, which is a moment after this first runs.
        Task {
            for _ in 0..<10 where !scanner.isScanning {
                try? scanner.startScanning()
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }

    func makeCoordinator() -> Coordinator { Coordinator(read: read) }

    final class Coordinator: DataScannerViewControllerDelegate {
        var read: (String) -> Void
        init(read: @escaping (String) -> Void) { self.read = read }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let barcode) in items { if let code = barcode.payloadStringValue { return read(code) } }
        }
    }
}
