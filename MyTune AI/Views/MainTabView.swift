import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0  // 0=Listen, 1=Gallery, 2=Settings
    
    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(selectedTab: $selectedTab)
                .tabItem {
                    Label(L10n.Tab.listen, systemImage: "house.fill")
                }
                .tag(0)
            
            LibraryView()
                .tabItem {
                    Label(L10n.Tab.gallery, systemImage: "music.note.list")
                }
                .tag(1)
            
            SettingsView(selectedTab: $selectedTab)
                .tabItem {
                    Label(L10n.Tab.settings, systemImage: "gearshape.fill")
                }
                .tag(2)
        }
        .preferredColorScheme(.dark)
    }
}
