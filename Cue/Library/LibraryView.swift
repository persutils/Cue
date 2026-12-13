import SwiftUI

struct LibraryView: View {
    let store: Store
    @State private var editing: Show?
    @State private var pendingDelete: PendingDelete?

    var body: some View {
        let shows = store.library.shows
        let movies = store.library.movies.filter(\.isMonitored)
        List {
            if !shows.isEmpty {
                Section("TV Shows") {
                    ForEach(shows) { show in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(show.title)
                                Text(show.monitoring.summary).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Edit…") { editing = show }
                        }
                        .contextMenu {
                            Button("Delete…", role: .destructive) {
                                pendingDelete = PendingDelete(title: show.title) {
                                    store.update { $0.shows.removeAll { $0.tmdbID == show.tmdbID } }
                                }
                            }
                        }
                    }
                }
            }
            if !movies.isEmpty {
                Section("Movies") {
                    ForEach(movies) { movie in
                        HStack {
                            Text(movie.title)
                            Spacer()
                            Button("Mark Done") {
                                store.update { library in
                                    if let index = library.movies.firstIndex(where: { $0.tmdbID == movie.tmdbID }) {
                                        library.movies[index].done = true
                                    }
                                }
                            }
                        }
                        .contextMenu {
                            Button("Delete…", role: .destructive) {
                                pendingDelete = .movie(movie, in: store)
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if shows.isEmpty && movies.isEmpty {
                ContentUnavailableView("Nothing Monitored", systemImage: "tv",
                                       description: Text("Use Search to add shows and movies."))
            }
        }
        .sheet(item: $editing) { show in
            MonitoringSheet(store: store, tmdbID: show.tmdbID, title: show.title, existing: show.monitoring)
        }
        .confirmingDelete($pendingDelete)
    }
}

struct PendingDelete {
    let title: String
    let delete: () -> Void

    static func movie(_ movie: Movie, in store: Store) -> PendingDelete {
        PendingDelete(title: movie.title) {
            store.update { $0.movies.removeAll { $0.tmdbID == movie.tmdbID } }
        }
    }
}

extension View {
    func confirmingDelete(_ pending: Binding<PendingDelete?>) -> some View {
        confirmationDialog(
            "Delete “\(pending.wrappedValue?.title ?? "")”?",
            isPresented: Binding(get: { pending.wrappedValue != nil }, set: { if !$0 { pending.wrappedValue = nil } }),
            presenting: pending.wrappedValue
        ) { item in
            Button("Delete", role: .destructive, action: item.delete)
        } message: { _ in
            Text("This can't be undone.")
        }
    }
}
