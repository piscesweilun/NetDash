import Foundation

func getMacAddress(from ipAddress: String) -> String? {
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RTF_LLINFO]
    var len: Int = 0
    if sysctl(&mib, u_int(mib.count), nil, &len, nil, 0) < 0 { return nil }
    
    var buffer = [UInt8](repeating: 0, count: len)
    if sysctl(&mib, u_int(mib.count), &buffer, &len, nil, 0) < 0 { return nil }
    
    var ptr = buffer.withUnsafeBufferPointer { $0.baseAddress! }
    let end = ptr.advanced(by: len)
    
    while ptr < end {
        let msg = ptr.withMemoryRebound(to: rt_msghdr.self, capacity: 1) { $0.pointee }
        let msgLen = Int(msg.rtm_msglen)
        if msgLen == 0 { break }
        
        let saPtr = ptr.advanced(by: MemoryLayout<rt_msghdr>.stride)
        let saIn = saPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
        
        var ipBuffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        var addr = saIn.sin_addr
        inet_ntop(AF_INET, &addr, &ipBuffer, socklen_t(INET_ADDRSTRLEN))
        let targetIP = String(cString: ipBuffer)
        
        if targetIP == ipAddress {
            let sdlPtr = saPtr.advanced(by: Int(saIn.sin_len))
            let sdl = sdlPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
            
            if sdl.sdl_family == AF_LINK && sdl.sdl_alen == 6 {
                let macPtr = sdlPtr.advanced(by: Int(sdl.sdl_nlen) + MemoryLayout.offset(of: \sockaddr_dl.sdl_data)!)
                let macArray = Array(UnsafeBufferPointer(start: macPtr.assumingMemoryBound(to: UInt8.self), count: 6))
                
                return macArray.map { String(format: "%02X", $0) }.joined(separator: ":")
            }
        }
        ptr = ptr.advanced(by: msgLen)
    }
    return nil
}

print(getMacAddress(from: "192.168.213.1") ?? "Not found")
