import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(switchToImport: { selectedTab = 2 })
                .tabItem {
                    Label("Overview", systemImage: "waveform.path.ecg.rectangle")
                }
                .tag(0)

            TrendsView()
                .tabItem {
                    Label("Trends", systemImage: "chart.xyaxis.line")
                }
                .tag(1)

            ImportView(onSaved: { selectedTab = 0 })
                .tabItem {
                    Label("Import", systemImage: "doc.viewfinder")
                }
                .tag(2)

            LibraryView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical")
                }
                .tag(3)
        }
        .tint(AppTheme.accent)
    }
}
