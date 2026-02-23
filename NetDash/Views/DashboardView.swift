import SwiftUI

struct DashboardView: View {
    @StateObject private var viewModel = DeviceViewModel()
    @State private var selectedFilter: DeviceFilter? = .all
    @State private var selectedDevice: Device?
    
    enum DeviceFilter: Hashable {
        case all
        case type(DeviceType)
        case offline
    }
    
    var filteredDevices: [Device] {
        switch selectedFilter {
        case .all, .none:
            return viewModel.devices
        case .type(let type):
            return viewModel.devices.filter { $0.type == type }
        case .offline:
            return viewModel.devices.filter { !$0.status.isOnline }
        }
    }
    
    var body: some View {
        NavigationSplitView {
            SidebarView(selectedFilter: $selectedFilter)
                .navigationTitle("NetDash")
        } content: {
            DeviceListView(devices: filteredDevices, selectedDevice: $selectedDevice)
                .navigationTitle(filterTitle)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: {
                            if viewModel.isScanning {
                                viewModel.stopScan()
                            } else {
                                viewModel.startScan()
                            }
                        }) {
                            Label(viewModel.isScanning ? "Stop Scan" : "Scan", systemImage: viewModel.isScanning ? "stop.circle" : "arrow.clockwise")
                        }
                    }
                }
        } detail: {
            if let device = selectedDevice {
                DeviceDetailView(device: device)
            } else {
                Text("Select a device to view details")
                    .foregroundColor(.secondary)
            }
        }
        .environmentObject(viewModel)
    }
    
    var filterTitle: String {
        switch selectedFilter {
        case .all, .none: return "All Devices"
        case .type(let type): return "\(type.rawValue)s"
        case .offline: return "Offline Devices"
        }
    }
}

#Preview {
    DashboardView()
}
