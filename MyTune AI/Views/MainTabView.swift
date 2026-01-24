import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0  // 0=Listen, 1=Gallery, 2=Settings
    
    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Listen", systemImage: "house.fill")
                }
                .tag(0)
            
            LibraryView()
                .tabItem {
                    Label("Gallery", systemImage: "music.note.list")
                }
                .tag(1)
            
            SettingsView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(2)
        }
        .preferredColorScheme(.dark)
    }
}
