import SwiftUI

/// Multi-select sources without requiring users to copy IDs on the TV.
struct SlideshowSourceSettingsView: View {
    let networkService: NetworkService
    let onSave: (SlideshowConfig) -> Void
    @State private var initiallySelectedAlbumIDs: Set<String>
    @State private var initiallySelectedPersonIDs: Set<String>
    @State private var albumIDs: Set<String>
    @State private var personIDs: Set<String>
    @State private var albums: [ImmichAlbum] = []
    @State private var people: [Person] = []
    @State private var unavailableAlbumIDs: [String] = []
    @State private var unavailablePersonIDs: [String] = []
    @State private var loading = true
    @State private var loadError = false
    @FocusState private var focusedSource: SourceFocus?

    private enum SourceFocus: Hashable {
        case album(String)
        case person(String)
    }

    init(networkService: NetworkService, initialConfig: SlideshowConfig, onSave: @escaping (SlideshowConfig) -> Void) {
        self.networkService = networkService
        self.onSave = onSave
        _initiallySelectedAlbumIDs = State(initialValue: Set(initialConfig.albumIds))
        _initiallySelectedPersonIDs = State(initialValue: Set(initialConfig.personIds))
        _albumIDs = State(initialValue: Set(initialConfig.albumIds))
        _personIDs = State(initialValue: Set(initialConfig.personIds))
    }

    private var sortedAlbums: [ImmichAlbum] {
        albums.sorted {
            let leftSelected = initiallySelectedAlbumIDs.contains($0.id)
            let rightSelected = initiallySelectedAlbumIDs.contains($1.id)
            if leftSelected != rightSelected { return leftSelected }
            return $0.albumName.localizedCaseInsensitiveCompare($1.albumName) == .orderedAscending
        }
    }

    private var sortedPeople: [Person] {
        people.sorted {
            let leftSelected = initiallySelectedPersonIDs.contains($0.id)
            let rightSelected = initiallySelectedPersonIDs.contains($1.id)
            if leftSelected != rightSelected { return leftSelected }
            return $0.primaryTitle.localizedCaseInsensitiveCompare($1.primaryTitle) == .orderedAscending
        }
    }

    var body: some View {
        ZStack {
            SharedGradientBackground().ignoresSafeArea()
            VStack(spacing: 20) {
                Text("Slideshow Sources").font(.largeTitle.bold())
                Text("Changes save automatically. Select none to use all photos.")
                    .foregroundStyle(.secondary)
                if loading {
                    ProgressView("Loading sources…")
                        .frame(maxHeight: .infinity)
                } else {
                    if loadError {
                        Text("Some sources could not be loaded. Existing selections are preserved.")
                            .foregroundStyle(.yellow)
                    }
                    HStack(alignment: .top, spacing: 32) {
                        sourceColumn(title: "Albums", emptyMessage: "No albums found.", empty: albums.isEmpty && unavailableAlbumIDs.isEmpty) {
                            ForEach(unavailableAlbumIDs, id: \.self) { id in
                                sourceButton("Unavailable album: \(id)", selected: albumIDs.contains(id), focus: .album(id)) {
                                    toggleAlbum(id)
                                }
                            }
                            ForEach(sortedAlbums) { album in
                                sourceButton(album.albumName, selected: albumIDs.contains(album.id), focus: .album(album.id)) {
                                    toggleAlbum(album.id)
                                }
                            }
                        }
                        sourceColumn(title: "People", emptyMessage: "No people found.", empty: people.isEmpty && unavailablePersonIDs.isEmpty) {
                            ForEach(unavailablePersonIDs, id: \.self) { id in
                                sourceButton("Unavailable person: \(id)", selected: personIDs.contains(id), focus: .person(id)) {
                                    togglePerson(id)
                                }
                            }
                            ForEach(sortedPeople) { person in
                                sourceButton(person.primaryTitle, selected: personIDs.contains(person.id), focus: .person(person.id)) {
                                    togglePerson(person.id)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 80)
            .padding(.vertical, 50)
        }
        .task { await loadSources() }
    }

    private func sourceColumn<Content: View>(title: LocalizedStringKey, emptyMessage: LocalizedStringKey, empty: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold()).padding(.horizontal, 24)
            ScrollView {
                LazyVStack(spacing: 12) {
                    if empty {
                        Text(emptyMessage)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    content()
                }
                .padding(24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .focusSection()
    }

    private func sourceButton(_ title: String, selected: Bool, focus: SourceFocus, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "circle")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SettingsActionButtonStyle())
        .focused($focusedSource, equals: focus)
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private func toggleAlbum(_ id: String) {
        if albumIDs.contains(id) { albumIDs.remove(id) } else { albumIDs.insert(id) }
        saveSelection()
    }

    private func togglePerson(_ id: String) {
        if personIDs.contains(id) { personIDs.remove(id) } else { personIDs.insert(id) }
        saveSelection()
    }

    private func saveSelection() {
        onSave(SlideshowConfig(albumIds: albumIDs.sorted(), personIds: personIDs.sorted()))
    }

    @MainActor private func loadSources() async {
        let albumService = AlbumService(networkService: networkService)
        let peopleService = PeopleService(networkService: networkService)
        do {
            albums = try await albumService.fetchAlbums()
                .filter { $0.albumName != AppConstants.configAlbumName }
        } catch { loadError = true }
        do {
            var page = 1
            while true {
                let result = try await peopleService.getPeoplePage(page: page, size: 100)
                people.append(contentsOf: result.people)
                guard result.hasNextPage == true && !result.people.isEmpty else { break }
                page += 1
            }
            people = people.filter { !($0.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
        } catch { loadError = true }
        unavailableAlbumIDs = initiallySelectedAlbumIDs.subtracting(Set(albums.map(\.id))).sorted()
        unavailablePersonIDs = initiallySelectedPersonIDs.subtracting(Set(people.map(\.id))).sorted()
        loading = false
        if let id = unavailableAlbumIDs.first ?? sortedAlbums.first?.id {
            focusedSource = .album(id)
        } else if let id = unavailablePersonIDs.first ?? sortedPeople.first?.id {
            focusedSource = .person(id)
        }
    }
}
