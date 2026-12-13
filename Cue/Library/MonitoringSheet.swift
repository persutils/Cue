import SwiftUI

/// Adds a show, or changes the monitoring of one already in the library.
struct MonitoringSheet: View {
    let store: Store
    let tmdbID: Int
    let title: String
    let existing: Monitoring?

    @Environment(\.dismiss) private var dismiss
    @State private var choice: Choice
    @State private var seasons: Set<Int>
    @State private var details: TMDB.TVDetails?
    @State private var error: String?

    private enum Choice: CaseIterable {
        case all, future, currentSeason, specific, paused
    }

    init(store: Store, tmdbID: Int, title: String, existing: Monitoring?) {
        self.store = store
        self.tmdbID = tmdbID
        self.title = title
        self.existing = existing
        let choice: Choice
        var seasons: Set<Int> = []
        switch existing {
        case .all, nil: choice = .all
        case .futureOnly: choice = .future
        case .currentSeasonOnward: choice = .currentSeason
        case .specificSeasons(let list): choice = .specific; seasons = Set(list)
        case .paused: choice = .paused
        }
        _choice = State(initialValue: choice)
        _seasons = State(initialValue: seasons)
    }

    var body: some View {
        Form {
            Section(title) {
                Picker("Monitor", selection: $choice) {
                    ForEach(Choice.allCases, id: \.self) { Text(label(for: $0)).tag($0) }
                }
                .pickerStyle(.radioGroup)
            }
            if choice == .specific, let details {
                Section("Seasons") {
                    ForEach(details.seasons.filter { $0.seasonNumber > 0 }) { season in
                        Toggle(season.name, isOn: Binding(
                            get: { seasons.contains(season.seasonNumber) },
                            set: { if $0 { seasons.insert(season.seasonNumber) } else { seasons.remove(season.seasonNumber) } }
                        ))
                    }
                }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
            } else if details == nil {
                ProgressView()
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(existing == nil ? "Add" : "Save", action: save)
                    .disabled(details == nil || (choice == .specific && seasons.isEmpty))
            }
        }
        .task {
            do {
                details = try await TMDB.tvDetails(tmdbID)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    // Keep a stored cutoff when its option is unchanged, so editing doesn't move the monitored range.
    private var currentSeason: Int? {
        if case .currentSeasonOnward(let season) = existing { return season }
        return details?.currentSeason
    }

    private func label(for choice: Choice) -> String {
        switch choice {
        case .all: "All Episodes"
        case .future: "Future Episodes"
        case .currentSeason: currentSeason.map { "Current Season Onward (Season \($0))" } ?? "Current Season Onward"
        case .specific: "Specific Seasons"
        case .paused: "Paused"
        }
    }

    private func save() {
        guard let details else { return }
        let monitoring: Monitoring
        switch choice {
        case .all: monitoring = .all
        case .future:
            if case .futureOnly(let from) = existing {
                monitoring = .futureOnly(from: from)
            } else {
                monitoring = .futureOnly(from: Calendar.current.startOfDay(for: .now))
            }
        case .currentSeason: monitoring = .currentSeasonOnward(season: currentSeason ?? details.currentSeason)
        case .specific: monitoring = .specificSeasons(seasons: seasons.sorted())
        case .paused: monitoring = .paused
        }
        store.update { library in
            if let index = library.shows.firstIndex(where: { $0.tmdbID == tmdbID }) {
                library.shows[index].monitoring = monitoring
                library.shows[index].imdbID = details.imdbID ?? library.shows[index].imdbID
            } else {
                library.shows.append(Show(tmdbID: tmdbID, imdbID: details.imdbID, title: title, monitoring: monitoring))
            }
        }
        dismiss()
    }
}

extension Monitoring {
    var summary: String {
        switch self {
        case .all: "All episodes"
        case .futureOnly(let from): "Episodes from \(from.formatted(date: .abbreviated, time: .omitted))"
        case .currentSeasonOnward(let season): "Season \(season) onward"
        case .specificSeasons(let seasons):
            seasons.count == 1 ? "Season \(seasons[0])" : "Seasons \(seasons.map(String.init).joined(separator: ", "))"
        case .paused: "Paused"
        }
    }
}
