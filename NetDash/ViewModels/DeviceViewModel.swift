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
        // Optionally add an offline mock device just to show UI states initially
        devices.append(caseOfflineDevice())
    }
    
    private func setupBindings() {
        // Observe scanner devices and merge with any offline mock devices
        scanner.$discoveredDevices
            .receive(on: RunLoop.main)
            .sink { [weak self] scannedDevices in
                guard let self = self else { return }
                // Keep the mock offline device and add scanned ones
                let offlineMocks = self.devices.filter { !$0.status.isOnline }
                self.devices = scannedDevices + offlineMocks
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
    
    private func caseOfflineDevice() -> Device {
        var d = Device(
            hostname: "Old-RaspberryPi",
            ipAddress: "192.168.1.150",
            macAddress: "B8:27:EB:11:22:33",
            vendor: "Raspberry Pi Foundation",
            status: .offline,
            services: []
        )
        d.lastSeen = Date().addingTimeInterval(-86400 * 2) // 2 days ago
        return d
    }
}
