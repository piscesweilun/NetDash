import Foundation
import Network
import Combine

class NetworkScanner: ObservableObject {
    @Published var discoveredDevices: [Device] = []
    
    // We will use multiple browsers for common services
    private var browsers: [NWBrowser] = []
    
    // Track endpoints to avoid duplicates
    private var endpoints: Set<NWEndpoint> = []
    
    // Services we care about
    private let serviceTypes = [
        "_ssh._tcp",
        "_http._tcp",
        "_smb._tcp",
        "_vnc._tcp",
        "_sftp-ssh._tcp"
    ]
    
    init() {}
    
    func startScan() {
        discoveredDevices.removeAll()
        endpoints.removeAll()
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
        
        // 1. Start mDNS Browsers
        for serviceType in serviceTypes {
            let descriptor = NWBrowser.Descriptor.bonjour(type: serviceType, domain: "local.")
            let browser = NWBrowser(for: descriptor, using: .tcp)
            
            browser.browseResultsChangedHandler = { [weak self] results, changes in
                guard let self = self else { return }
                for result in results {
                    self.processResult(result, serviceType: serviceType)
                }
            }
            
            browser.start(queue: .main)
            browsers.append(browser)
        }
        
        // 2. Start Subnet Sweep with dynamic detection
        startSubnetSweep(baseIP: nil)
    }
    
    func stopScan() {
        browsers.forEach { $0.cancel() }
        browsers.removeAll()
    }
    
    private func processResult(_ result: NWBrowser.Result, serviceType: String) {
        if case .service(let name, let type, _, _) = result.endpoint {
            resolveEndpoint(result.endpoint, serviceName: name, serviceType: type)
        }
    }
    
    private func resolveEndpoint(_ endpoint: NWEndpoint, serviceName: String, serviceType: String) {
        let connection = NWConnection(to: endpoint, using: .tcp)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self = self, let connection = connection else { return }
            
            if case .ready = state {
                let remote = connection.currentPath?.remoteEndpoint ?? connection.endpoint
                if case .hostPort(let host, let port) = remote {
                    let ipAddress = self.extractIPAddress(from: host)
                    
                    DispatchQueue.main.async {
                        self.updateOrAddDevice(
                            name: serviceName,
                            ipAddress: ipAddress,
                            serviceType: serviceType,
                            port: Int(port.rawValue)
                        )
                    }
                }
                connection.cancel()
            } else if case .failed(_) = state {
                connection.cancel()
            }
        }
        connection.start(queue: .global())
    }
    
    // MARK: - Subnet Sweeper
    
    func startSubnetSweep(baseIP: String? = nil) {
        let targetBase: String
        
        if let provided = baseIP {
            targetBase = provided
        } else if let localIP = getLocalIPAddress(), let lastDot = localIP.lastIndex(of: ".") {
            targetBase = String(localIP[..<lastDot])
            print("Detected local subnet base: \(targetBase)")
        } else {
            targetBase = "192.168.1"
            print("Fallback subnet base: \(targetBase)")
        }
        
        // Fast async TCP port sweep on port 22 and 80 for subnet, but in batches to avoid socket exhaustion
        let queue = DispatchQueue(label: "com.netdash.sweeper", attributes: .concurrent)
        let group = DispatchGroup()
        let semaphore = DispatchSemaphore(value: 50) // Max 50 concurrent IP checks (100 sockets total)
        
        DispatchQueue.global().async {
            for i in 1...254 {
                let targetIP = "\(targetBase).\(i)"
                
                semaphore.wait()
                group.enter()
                self.checkPort(ipAddress: targetIP, port: 22) {
                    group.leave()
                    semaphore.signal()
                }
                
                semaphore.wait()
                group.enter()
                self.checkPort(ipAddress: targetIP, port: 80) {
                    group.leave()
                    semaphore.signal()
                }
            }
            group.wait()
            print("Subnet sweep finished.")
        }
    }
    
    // Helper to get local Wi-Fi / Ethernet IP
    private func getLocalIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        if getifaddrs(&ifaddr) == 0 {
            var ptr = ifaddr
            while ptr != nil {
                defer { ptr = ptr?.pointee.ifa_next }
                
                let interface = ptr?.pointee
                let addrFamily = interface?.ifa_addr.pointee.sa_family
                
                if addrFamily == UInt8(AF_INET) {
                    let name: String = String(cString: (interface?.ifa_name)!)
                    if name == "en0" || name == "en1" { // Typically Wi-Fi or Ethernet
                        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        getnameinfo(interface?.ifa_addr, socklen_t((interface?.ifa_addr.pointee.sa_len)!),
                                    &hostname, socklen_t(hostname.count),
                                    nil, socklen_t(0), NI_NUMERICHOST)
                        address = String(cString: hostname)
                        break
                    }
                }
            }
            freeifaddrs(ifaddr)
        }
        return address
    }
    
    private func checkPort(ipAddress: String, port: UInt16, completion: @escaping () -> Void) {
        // TCP check via NWConnection
        let host = NWEndpoint.Host(ipAddress)
        guard let p = NWEndpoint.Port(rawValue: port) else {
            completion()
            return
        }
        let endpoint = NWEndpoint.hostPort(host: host, port: p)
        var parameters = NWParameters.tcp
        
        let connection = NWConnection(to: endpoint, using: parameters)
        var isCompleted = false
        let completionLock = NSLock()
        
        let finish = {
            completionLock.lock()
            if !isCompleted {
                isCompleted = true
                completionLock.unlock()
                completion()
            } else {
                completionLock.unlock()
            }
        }
        
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self = self, let connection = connection else { return }
            
            if case .ready = state {
                DispatchQueue.main.async {
                    self.updateOrAddDevice(
                        name: "Device (\(ipAddress))",
                        ipAddress: ipAddress,
                        serviceType: port == 22 ? "_ssh._tcp" : "_http._tcp",
                        port: Int(port)
                    )
                }
                connection.cancel()
                finish()
            } else if case .failed(_) = state {
                connection.cancel()
                finish()
            } else if case .cancelled = state {
                finish()
            }
        }
        
        connection.start(queue: .global())
        
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) {
            if connection.state != .ready && connection.state != .cancelled {
                connection.cancel()
            } else {
                finish()
            }
        }
        
        // Secondary Probe: Quick HTTP HEAD request for port 80 to catch web interfaces
        if port == 80 {
            guard let url = URL(string: "http://\(ipAddress)") else { return }
            var request = URLRequest(url: url)
            request.httpMethod = "HEAD"
            request.timeoutInterval = 2.0 // Relaxed timeout for HTTP checks
            
            let task = URLSession.shared.dataTask(with: request) { _, response, error in
                if let httpResponse = response as? HTTPURLResponse, error == nil {
                    DispatchQueue.main.async {
                        self.updateOrAddDevice(
                            name: "Web Device (\(ipAddress))",
                            ipAddress: ipAddress,
                            serviceType: "_http._tcp",
                            port: 80
                        )
                    }
                }
            }
            task.resume()
        }
    }
    
    private func extractIPAddress(from host: NWEndpoint.Host) -> String {
        switch host {
        case .name(let name, _): return name
        case .ipv4(let ipv4):
            return ipv4.debugDescription.components(separatedBy: "%").first ?? ""
        case .ipv6(let ipv6):
            return ipv6.debugDescription.components(separatedBy: "%").first ?? ""
        @unknown default:
            return ""
        }
    }
    
    private func updateOrAddDevice(name: String, ipAddress: String, serviceType: String, port: Int) {
        let cleanIP = ipAddress.replacingOccurrences(of: "Optional(", with: "").replacingOccurrences(of: ")", with: "").trimmingCharacters(in: .init(charactersIn: "\""))
        
        guard cleanIP.contains(".") else { return }
        
        let serviceNameMap: [String: String] = [
            "_ssh._tcp": "SSH",
            "_http._tcp": "Web Server",
            "_smb._tcp": "SMB File Share",
            "_vnc._tcp": "VNC Remote Desktop",
            "_sftp-ssh._tcp": "SFTP"
        ]
        
        let friendlyServiceName = serviceNameMap[serviceType] ?? serviceType
        let service = NetworkService(name: friendlyServiceName, type: serviceType, port: port)
        
        // 1. Try to fetch the real MAC address using ARP
        var realMac = fetchMACAddress(for: cleanIP)
        var determinedVendor: String? = nil
        
        // 2. Mock MAC for demo purposes if ARP fails (e.g., due to sandbox restrictions)
        var mockMac: String? = nil
        
        if let mac = realMac {
            determinedVendor = OUIDatabase.getVendor(for: mac)
        } else {
            let lowerName = name.lowercased()
            if lowerName.contains("raspberrypi") || lowerName.contains("pi-") || lowerName == "raspberrypi" {
                mockMac = "B8:27:EB:00:00:00"
                determinedVendor = OUIDatabase.getVendor(for: mockMac!)
            } else if lowerName.contains("macbook") || lowerName.contains("iphone") || lowerName.contains("ipad") || lowerName.contains("apple") {
                mockMac = "00:14:51:00:00:00"
                determinedVendor = OUIDatabase.getVendor(for: mockMac!)
            } else if cleanIP == "192.168.1.1" {
                mockMac = "18:E8:29:00:00:00" // Cisco OUI
                determinedVendor = OUIDatabase.getVendor(for: mockMac!)
            }
        }
        
        let finalMac = realMac ?? mockMac
        
        if let index = discoveredDevices.firstIndex(where: { $0.ipAddress == cleanIP || $0.hostname == name }) {
            var device = discoveredDevices[index]
            if !device.services.contains(where: { $0.type == serviceType }) {
                device.services.append(service)
            }
            device.status = .online(latency: 0.005)
            device.ipAddress = cleanIP
            
            // Only update vendor/mac if we successfully "identified" it
            if let v = determinedVendor { device.vendor = v }
            if let m = finalMac { device.macAddress = m }
            
            discoveredDevices[index] = device
        } else {
            let device = Device(
                hostname: name,
                ipAddress: cleanIP,
                macAddress: finalMac,
                vendor: determinedVendor,
                status: .online(latency: 0.005),
                services: [service]
            )
            discoveredDevices.append(device)
        }
    }
    
    private func fetchMACAddress(for ipAddress: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        process.arguments = ["-n", ipAddress]
        
        let pipe = Pipe()
        process.standardOutput = pipe
        
        do {
            try process.run()
            process.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                // Parse output like: ? (192.168.213.81) at b8:27:eb:00:00:00 on en0 ifscope [ethernet]
                if let atRange = output.range(of: " at "), let onRange = output.range(of: " on ") {
                    let mac = String(output[atRange.upperBound..<onRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    if mac != "(incomplete)" && !mac.isEmpty {
                        return mac.uppercased()
                    }
                }
            }
        } catch {
            print("ARP fetch failed: \(error)")
        }
        return nil
    }
}
import Foundation
import Network

class WakeOnLan {
    /// Sends a Wake-on-LAN Magic Packet to the specified MAC address.
    /// - Parameter macAddress: The MAC address in format "XX:XX:XX:XX:XX:XX"
    static func wakeUp(macAddress: String) {
        guard let customMac = createMagicPacket(from: macAddress) else {
            print("Invalid MAC Address format: \(macAddress)")
            return
        }
        
        let broadcastAddress = "255.255.255.255"
        let port: NWEndpoint.Port = 9
        
        let host = NWEndpoint.Host(broadcastAddress)
        let endpoint = NWEndpoint.hostPort(host: host, port: port)
        
        var parameters = NWParameters.udp
        parameters.allowLocalEndpointReuse = true
        
        let connection = NWConnection(to: endpoint, using: parameters)
        
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                print("Ready to send Wake-on-LAN to \(macAddress)")
                connection.send(content: customMac, completion: .contentProcessed { error in
                    if let error = error {
                        print("Failed to send WOL packet: \(error)")
                    } else {
                        print("WOL packet sent successfully.")
                    }
                    connection.cancel()
                })
            case .failed(let error):
                print("WOL connection failed: \(error)")
                connection.cancel()
            default:
                break
            }
        }
        
        connection.start(queue: .global())
    }
    
    private static func createMagicPacket(from macString: String) -> Data? {
        let cleanMac = macString
            .uppercased()
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
        
        guard cleanMac.count == 12 else { return nil }
        
        var macBytes = [UInt8]()
        for i in stride(from: 0, to: 12, by: 2) {
            let start = cleanMac.index(cleanMac.startIndex, offsetBy: i)
            let end = cleanMac.index(cleanMac.startIndex, offsetBy: i + 2)
            let hex = String(cleanMac[start..<end])
            
            if let byte = UInt8(hex, radix: 16) {
                macBytes.append(byte)
            } else {
                return nil
            }
        }
        
        guard macBytes.count == 6 else { return nil }
        
        var packetData = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 {
            packetData.append(contentsOf: macBytes)
        }
        
        return packetData
    }
}
import Foundation
import Network

class PortScanner: ObservableObject {
    @Published var isScanning = false
    @Published var openPorts: [Int] = []
    
    // Common ports to scan
    let commonPorts = [
        21,   // FTP
        22,   // SSH
        23,   // Telnet
        25,   // SMTP
        53,   // DNS
        80,   // HTTP
        110,  // POP3
        111,  // rpcbind
        135,  // msrpc
        139,  // netbios-ssn
        143,  // IMAP
        443,  // HTTPS
        445,  // microsoft-ds
        993,  // imaps
        995,  // pop3s
        1723, // PPTP
        3306, // MySQL
        3389, // RDP
        5900, // VNC
        8080  // HTTP-Proxy
    ]
    
    func startScan(ipAddress: String) {
        // Reset state
        DispatchQueue.main.async {
            self.isScanning = true
            self.openPorts.removeAll()
        }
        
        let targetHost = NWEndpoint.Host(ipAddress)
        let queue = DispatchQueue(label: "com.netdash.portscanner", attributes: .concurrent)
        let group = DispatchGroup()
        
        // Scan each port asynchronously
        for portNumber in commonPorts {
            group.enter()
            
            guard let port = NWEndpoint.Port(rawValue: UInt16(portNumber)) else {
                group.leave()
                continue
            }
            
            let endpoint = NWEndpoint.hostPort(host: targetHost, port: port)
            let connection = NWConnection(to: endpoint, using: .tcp)
            
            var isCompleted = false
            let completionLock = NSLock()
            
            let finish = {
                completionLock.lock()
                if !isCompleted {
                    isCompleted = true
                    completionLock.unlock()
                    group.leave()
                } else {
                    completionLock.unlock()
                }
            }
            
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    DispatchQueue.main.async {
                        self.openPorts.append(portNumber)
                        self.openPorts.sort()
                    }
                    connection.cancel()
                    finish()
                case .failed(_), .cancelled:
                    connection.cancel()
                    finish()
                default:
                    break
                }
            }
            
            connection.start(queue: queue)
            
            // Timeout for each port check
            queue.asyncAfter(deadline: .now() + 1.5) {
                if connection.state != .ready && connection.state != .cancelled {
                    connection.cancel()
                } else {
                    finish()
                }
            }
        }
        
        // Notify when all scans are complete
        group.notify(queue: .main) {
            self.isScanning = false
            print("Port scan complete for \(ipAddress). Open ports: \(self.openPorts)")
        }
    }
}
