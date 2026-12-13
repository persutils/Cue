import SwiftUI

struct SearchView: View {
    let store: Store
    @State private var query = ""
    @State private var kind = TMDB.Kind.tv
    @State private var results: [TMDB.SearchResult] = []
    @State private var resultsKind = TMDB.Kind.tv
    @State private var searching = false
    @State private var error: String?
    @State private var addingMovies: Set<Int> = []
    @State private var addingShow: TMDB.SearchResult?
    @State private var failure: String?

    var body: some View {
        List(results) { result in
            HStack(spacing: 12) {
                AsyncImage(url: result.posterURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Image(systemName: "photo").foregroundStyle(.tertiary)
                }
                .frame(width: 46, height: 69)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(result.displayTitle).font(.headline)
                    if let year = result.year {
                        Text(year).foregroundStyle(.secondary)
                    }
                    if let overview = result.overview, !overview.isEmpty {
                        Text(overview).lineLimit(2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                addButton(for: result)
            }
        }
        .overlay {
            if searching {
                ProgressView()
            } else if let error {
                ContentUnavailableView("Search Failed", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if results.isEmpty {
                ContentUnavailableView("Search TMDB", systemImage: "magnifyingglass",
                                       description: Text("Type a title and press Return."))
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Search TMDB")
        .onSubmit(of: .search) { Task { await search() } }
        .toolbar {
            Picker("Type", selection: $kind) {
                Text("TV Shows").tag(TMDB.Kind.tv)
                Text("Movies").tag(TMDB.Kind.movie)
            }
            .pickerStyle(.segmented)
        }
        .onChange(of: kind) { Task { await search() } }
        .sheet(item: $addingShow) { result in
            MonitoringSheet(store: store, tmdbID: result.id, title: result.displayTitle, existing: nil)
        }
        .alert("Can't Add Movie", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
        } message: {
            Text(failure ?? "")
        }
    }

    @ViewBuilder private func addButton(for result: TMDB.SearchResult) -> some View {
        let library = store.library
        let added = resultsKind == .tv
            ? library.shows.contains { $0.tmdbID == result.id }
            : library.movies.contains { $0.tmdbID == result.id }
        if added {
            Text("Added").foregroundStyle(.secondary)
        } else if addingMovies.contains(result.id) {
            ProgressView().controlSize(.small)
        } else {
            Button("Add") {
                if resultsKind == .tv {
                    addingShow = result
                } else {
                    Task { await addMovie(result) }
                }
            }
        }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let kind = kind
        searching = true
        defer { searching = false }
        do {
            results = try await TMDB.search(text, kind: kind)
            resultsKind = kind
            error = nil
        } catch {
            results = []
            self.error = error.localizedDescription
        }
    }

    private func addMovie(_ result: TMDB.SearchResult) async {
        addingMovies.insert(result.id)
        defer { addingMovies.remove(result.id) }
        do {
            let details = try await TMDB.movieDetails(result.id)
            store.update { library in
                guard !library.movies.contains(where: { $0.tmdbID == result.id }) else { return }
                library.movies.append(Movie(tmdbID: result.id, imdbID: details.imdbID, title: result.displayTitle))
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}
