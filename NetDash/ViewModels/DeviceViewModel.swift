import Foundation
import Combine

@MainActor
class DeviceViewModel: ObservableObject {
    @Published var devices: [Device] = []
    @Published var isScanning: Bool = false
    
    private let scanner = NetworkScanner()
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        setupBindings()
    }
    
    private func setupBindings() {
        // Observe scanner devices and merge with any offline mock devices
        scanner.$discoveredDevices
            .receive(on: RunLoop.main)
            .sink { [weak self] scannedDevices in
                guard let self = self else { return }
                self.devices = scannedDevices
            }
            .store(in: &cancellables)
    }
    
    func startScan() {
        guard !isScanning else { return }
        isScanning = true
        scanner.startScan()
        
        // Auto stop after 15 seconds to save battery/network
        Task {
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            if self.isScanning {
                self.stopScan()
            }
        }
    }
    
    func stopScan() {
        isScanning = false
        scanner.stopScan()
    }
    
}
