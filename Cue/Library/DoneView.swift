import SwiftUI

struct DoneView: View {
    let store: Store
    @State private var pendingDelete: PendingDelete?

    var body: some View {
        let movies = store.library.movies.filter(\.done)
        List(movies) { movie in
            Text(movie.title)
                .contextMenu {
                    Button("Delete…", role: .destructive) {
                        pendingDelete = .movie(movie, in: store)
                    }
                }
        }
        .overlay {
            if movies.isEmpty {
                ContentUnavailableView("No Done Movies", systemImage: "checkmark.circle",
                                       description: Text("Movies you mark done appear here and are no longer checked."))
            }
        }
        .confirmingDelete($pendingDelete)
    }
}
