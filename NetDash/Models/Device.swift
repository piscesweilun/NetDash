import Foundation

enum DeviceType: String, CaseIterable, Identifiable {
    case raspberryPi = "Raspberry Pi"
    case apple = "Apple Device"
    case router = "Router/Gateway"
    case unknown = "Generic Device"
    
    var id: String { self.rawValue }
    
    var iconName: String {
        switch self {
        case .raspberryPi: return "logo.playstation" // Placeholder SF symbol
        case .apple: return "applelogo"
        case .router: return "network.router"
        case .unknown: return "desktopcomputer"
        }
    }
}

enum DeviceStatus: Equatable {
    case online(latency: TimeInterval)
    case offline
    case discovering
    
    var isOnline: Bool {
        if case .online = self { return true }
        return false
    }
}

struct NetworkService: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let type: String
    let port: Int
}

struct Device: Identifiable, Hashable {
    let id = UUID()
    var hostname: String
    var ipAddress: String
    var macAddress: String?
    var vendor: String?
    var sshUsername: String?
    
    var type: DeviceType {
        let lowerVendor = vendor?.lowercased() ?? ""
        let lowerHost = hostname.lowercased()
        
        if lowerVendor.contains("raspberry pi") || lowerHost.contains("raspberrypi") || lowerHost.hasPrefix("pi-") {
            return .raspberryPi
        }
        if lowerVendor.contains("apple") || lowerHost.contains("macbook") || lowerHost.contains("iphone") || lowerHost.contains("ipad") {
            return .apple
        }
        if ipAddress.hasSuffix(".1") || lowerHost.contains("router") || lowerHost.contains("ubiquiti") {
            return .router
        }
        return .unknown
    }
    
    var status: DeviceStatus = .discovering
    var services: [NetworkService] = []
    var lastSeen: Date = Date()
    
    // Hashable conformance
    static func == (lhs: Device, rhs: Device) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
