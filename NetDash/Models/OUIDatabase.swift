import Foundation

struct OUIDatabase {
    static func getVendor(for macAddress: String) -> String? {
        let cleanMac = macAddress
            .uppercased()
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
        
        guard cleanMac.count >= 6 else { return nil }
        let prefix = String(cleanMac.prefix(6))
        
        switch prefix {
        // Raspberry Pi Foundation
        case "B827EB", "DCA632", "E45F01", "28CDCE", "D83ADD", "2CFF5D":
            return "Raspberry Pi Foundation"
            
        // Apple Inc.
        case "001451", "0016CB", "0017F2", "001B63", "001CD1", "001D4F", "001E52", "001EC2", "0021E9", "002241", "002312", "002332", "0023DF", "002436", "002500", "00254B", "0025BC", "002608", "00264A", "0026B0", "0026BB", "002A54", "04F13E", "1040F3", "10DDB1", "14109F", "1C36BB":
            return "Apple Inc."
            
        // Asus
        case "000C6E", "00112F", "0013D4", "0015F2", "001731", "0018F3", "001A92", "001BFC", "001E8C", "002243", "002354":
            return "ASUSTek COMPUTER INC."
            
        // Generic Routers / Broadcom / Ubiquiti
        case "00259C", "0418D6", "18E829", "24A43C":
            return "Cisco"
        case "00156D", "0418D6", "002722", "18E829":
            return "Ubiquiti Networks Inc."
            
        default:
            return nil
        }
    }
}
