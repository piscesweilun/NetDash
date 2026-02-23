import SwiftUI

struct DeviceDetailView: View {
    let device: Device
    @State private var customSSHUsername: String = ""
    
    @Environment(\.openURL) private var openURL
    @StateObject private var portScanner = PortScanner()
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                headerSection
                
                // Network Details Card
                networkDetailsCard
                
                // Quick Actions
                quickActionsSection
                
                // Services Card
                if !device.services.isEmpty {
                    servicesCard
                }
                
                // Port Scanner Card
                portScannerCard
                
                Spacer()
            }
            .padding()
        }
    }
    
    // MARK: - Subviews
    
    private var headerSection: some View {
        VStack(spacing: 12) {
            Image(systemName: device.type.iconName)
                .resizable()
                .scaledToFit()
                .frame(width: 80, height: 80)
                .foregroundColor(colorForType(device.type))
            
            Text(device.hostname)
                .font(.largeTitle)
                .fontWeight(.bold)
            
            HStack {
                Circle()
                    .fill(device.status.isOnline ? Color.green : Color.red)
                    .frame(width: 12, height: 12)
                Text(statusText)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.top, 20)
    }
    
    private var networkDetailsCard: some View {
        GroupBox("Network Details") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("SSH User")
                        .foregroundColor(.secondary)
                    Spacer()
                    TextField("root / pi", text: $customSSHUsername)
                    .font(.system(.body, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .frame(width: 120)
                    .onAppear {
                        // Initialize local state when this view appears for a specific device
                        let defaultUser = device.type == .raspberryPi ? "pi" : "root"
                        customSSHUsername = device.sshUsername ?? defaultUser
                    }
                    .onChange(of: device) { newDevice in
                         let defaultUser = newDevice.type == .raspberryPi ? "pi" : "root"
                         customSSHUsername = newDevice.sshUsername ?? defaultUser
                    }
                }
                detailRow(title: "IP Address", value: device.ipAddress)
                detailRow(title: "MAC Address", value: device.macAddress ?? "Unknown")
                detailRow(title: "Vendor", value: device.vendor ?? "Unknown")
                detailRow(title: "Device Type", value: device.type.rawValue)
            }
            .padding(.top, 8)
        }
    }
    
    private var quickActionsSection: some View {
        HStack(spacing: 20) {
            if hasService("_ssh._tcp.") || device.type == .raspberryPi {
                actionButton(title: "SSH", icon: "terminal", color: .blue) {
                    launchSSH()
                }
            }
            
            if hasService("_http._tcp.") || hasService("_https._tcp.") || device.type == .router {
                actionButton(title: "Web", icon: "safari", color: .green) {
                    if let url = URL(string: "http://\(device.ipAddress)") {
                        openURL(url)
                    }
                }
            }
            
            if device.status.isOnline {
                actionButton(title: "Ping", icon: "network", color: .orange) {
                    // In a real app we might open a log window or terminal ping
                    print("Ping \(device.ipAddress)")
                }
                
                actionButton(title: "Scan Ports", icon: "magnifyingglass", color: .purple) {
                    if !portScanner.isScanning {
                        portScanner.startScan(ipAddress: device.ipAddress)
                    }
                }
            }
            
            if let mac = device.macAddress {
                actionButton(title: "Wake", icon: "bolt.fill", color: .yellow) {
                    WakeOnLan.wakeUp(macAddress: mac)
                }
            }
        }
        .padding(.vertical)
    }
    
    // MARK: - Actions
    
    private func launchSSH() {
        #if os(macOS)
        let defaultUser = device.type == .raspberryPi ? "pi" : "root"
        let user = customSSHUsername.isEmpty ? defaultUser : customSSHUsername
        if let url = URL(string: "ssh://\(user)@\(device.ipAddress)") {
            NSWorkspace.shared.open(url)
        }
        #else
        print("SSH launch is only supported on macOS")
        #endif
    }
    
    private var servicesCard: some View {
        GroupBox("Discovered Services") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(device.services) { service in
                    HStack {
                        Text(service.name)
                            .fontWeight(.medium)
                        Spacer()
                        Text("Port \(service.port)")
                            .foregroundColor(.secondary)
                            .font(.system(.body, design: .monospaced))
                    }
                    if service.id != device.services.last?.id {
                        Divider()
                    }
                }
            }
            .padding(.top, 8)
        }
    }
    
    private var portScannerCard: some View {
        GroupBox("Open Ports") {
            VStack(alignment: .leading, spacing: 12) {
                if portScanner.isScanning {
                    HStack {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Scanning common ports...")
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    }
                } else if portScanner.openPorts.isEmpty {
                    Text("No open ports found or scan not started.")
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                        .italic()
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 10) {
                        ForEach(portScanner.openPorts, id: \.self) { port in
                            Text("\(port)")
                                .font(.system(.body, design: .monospaced))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.blue.opacity(0.1))
                                .foregroundColor(.blue)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        }
    }
    
    // MARK: - Helpers
    
    private func detailRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
        }
    }
    
    private func actionButton(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack {
                Image(systemName: icon)
                    .font(.title)
                    .frame(width: 50, height: 50)
                    .background(color.opacity(0.1))
                    .foregroundColor(color)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(title)
                    .font(.caption)
            }
        }
        .buttonStyle(.plain)
    }
    
    private var statusText: String {
        switch device.status {
        case .online(let latency):
            return String(format: "Online (%.1f ms)", latency * 1000)
        case .offline:
            return "Offline"
        case .discovering:
            return "Discovering..."
        }
    }
    
    private func colorForType(_ type: DeviceType) -> Color {
        switch type {
        case .raspberryPi: return .red
        case .apple: return .primary
        case .router: return .blue
        case .unknown: return .gray
        }
    }
    
    private func hasService(_ type: String) -> Bool {
        device.services.contains(where: { $0.type == type })
    }
}
