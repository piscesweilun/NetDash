import SwiftUI

struct SidebarView: View {
    @Binding var selectedFilter: DashboardView.DeviceFilter?
    
    var body: some View {
        List(selection: $selectedFilter) {
            Section("Network") {
                NavigationLink(value: DashboardView.DeviceFilter.all) {
                    Label("All Devices", systemImage: "network")
                }
            }
            
            Section("Device Types") {
                ForEach(DeviceType.allCases) { type in
                    NavigationLink(value: DashboardView.DeviceFilter.type(type)) {
                        Label(type.rawValue, systemImage: type.iconName)
                    }
                }
            }
            
            Section("Status") {
                NavigationLink(value: DashboardView.DeviceFilter.offline) {
                    Label("Offline", systemImage: "wifi.slash")
                }
            }
        }
        .listStyle(.sidebar)
    }
}
