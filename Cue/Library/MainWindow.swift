import SwiftUI

struct MainWindow: View {
    let store: Store

    var body: some View {
        TabView {
            Tab("Search", systemImage: "magnifyingglass") { SearchView(store: store) }
            Tab("Library", systemImage: "books.vertical") { LibraryView(store: store) }
            Tab("Done", systemImage: "checkmark.circle") { DoneView(store: store) }
        }
        .tabViewStyle(.sidebarAdaptable)
        .safeAreaInset(edge: .bottom) {
            if let problem = store.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.bar)
            }
        }
        .frame(minWidth: 640, minHeight: 420)
    }
}
