import SwiftUI

struct DeviceListView: View {
    let devices: [Device]
    @Binding var selectedDevice: Device?
    
    var body: some View {
        List(devices, selection: $selectedDevice) { device in
            NavigationLink(value: device) {
                DeviceRow(device: device)
            }
        }
        .listStyle(.inset)
        .overlay {
            if devices.isEmpty {
                Text("No devices found")
                    .foregroundColor(.secondary)
            }
        }
    }
}

struct DeviceRow: View {
    let device: Device
    
    var body: some View {
        HStack {
            Image(systemName: device.type.iconName)
                .font(.title2)
                .frame(width: 30)
                .foregroundColor(colorForType(device.type))
            
            VStack(alignment: .leading) {
                Text(device.hostname)
                    .font(.headline)
                Text(device.ipAddress)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Status Indicator
            Circle()
                .fill(device.status.isOnline ? Color.green : Color.red)
                .frame(width: 10, height: 10)
        }
        .padding(.vertical, 4)
    }
    
    private func colorForType(_ type: DeviceType) -> Color {
        switch type {
        case .raspberryPi: return .red
        case .apple: return .primary
        case .router: return .blue
        case .unknown: return .gray
        }
    }
}
