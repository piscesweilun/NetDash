import Foundation

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
process.arguments = ["-n", "192.168.213.1"]

let pipe = Pipe()
process.standardOutput = pipe

do {
    try process.run()
    process.waitUntilExit()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    if let str = String(data: data, encoding: .utf8) {
        print("Output: \(str)")
    }
} catch {
    print("Error: \(error)")
}
