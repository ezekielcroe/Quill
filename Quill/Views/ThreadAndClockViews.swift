import SwiftUI
import SwiftData

// MARK: - Thread List

struct ThreadListView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var showNewThread = false
    @State private var showArchived = false

    var body: some View {
        List {
            ForEach(ThreadStatus.allCases) { status in
                let threads = threads(with: status)
                if !threads.isEmpty {
                    Section(status.displayName) {
                        ForEach(threads, id: \.id) { thread in
                            row(thread)
                        }
                    }
                }
            }
        }
        .navigationTitle("Threads")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Thread", systemImage: "plus") { showNewThread = true }
            }
            ToolbarItem {
                Toggle("Archived", systemImage: "archivebox", isOn: $showArchived)
            }
        }
        .sheet(isPresented: $showNewThread) {
            NewThreadSheet(campaign: campaign) { thread in
                router.navigate(to: .thread(id: thread.id))
            }
        }
        .overlay {
            if campaign.allThreads.filter({ showArchived || !$0.isArchived }).isEmpty {
                EmptyHint(icon: "point.topleft.down.to.point.bottomright.curvepath",
                          title: "No threads",
                          message: "Threads track storylines: a cast, clocks, and the events that advance them.")
            }
        }
    }

    private func threads(with status: ThreadStatus) -> [StoryThread] {
        campaign.allThreads
            .filter { $0.status == status && (showArchived || !$0.isArchived) }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    private func row(_ thread: StoryThread) -> some View {
        Button {
            router.navigate(to: .thread(id: thread.id))
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(thread.name)
                    if !thread.cast.isEmpty {
                        Text(thread.cast.map(\.name).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                AudienceBadge(audience: thread.audience)
                if !thread.activeClocks.isEmpty {
                    Text("\(thread.activeClocks.count) ⏱").font(.caption)
                }
            }
        }
        .buttonStyle(.row)
        .archiveDeleteMenu(
            recordName: thread.name,
            cascadeNote: "Deletes the thread and its clocks. Cast members and events are kept; only the connections are removed.",
            isArchived: thread.isArchived,
            onArchive: {
                modelContext.performUndoable(thread.isArchived ? "Unarchive Thread" : "Archive Thread") {
                    thread.isArchived.toggle()
                }
            },
            onDelete: {
                modelContext.performUndoable("Delete Thread") {
                    modelContext.delete(thread)
                }
            }
        )
    }
}

// MARK: - New Thread

struct NewThreadSheet: View {
    let campaign: Campaign
    let onCreate: (StoryThread) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
            }
            .formStyle(.grouped)
            .navigationTitle("New Thread")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 320)
        #endif
    }

    private func create() {
        let thread = modelContext.performUndoable("Create Thread") {
            let thread = StoryThread(name: name.trimmingCharacters(in: .whitespaces))
            thread.campaign = campaign
            modelContext.insert(thread)
            return thread
        }
        dismiss()
        onCreate(thread)
    }
}

// MARK: - Thread Detail

struct ThreadDetailView: View {
    @Bindable var thread: StoryThread
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router
    @State private var showCastPicker = false
    @State private var showNewClock = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $thread.name)
                    .font(.title3.bold())
                    .onSubmit { thread.touch() }
                Picker("Status", selection: statusBinding) {
                    ForEach(ThreadStatus.allCases) { Text($0.displayName).tag($0) }
                }
                LabeledContent("Visibility") { ShareMenu(item: thread, campaign: campaign) }
            }

            Section("Description") {
                TextEditor(text: descriptionBinding).frame(minHeight: 60)
                if !thread.threadDescription.isEmpty {
                    RichTextDisplay(source: thread.threadDescription, campaign: campaign)
                        .font(.callout)
                }
            }

            Section {
                ForEach(thread.cast, id: \.id) { member in
                    HStack {
                        Button(member.name) { router.navigate(to: .entity(id: member.id)) }
                            .buttonStyle(.row)
                        Button("Remove", systemImage: "minus.circle") {
                            modelContext.performUndoable("Remove Cast Member") {
                                thread.removeCastMember(member)
                                thread.touch()
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                Button("Add Cast Member", systemImage: "plus") { showCastPicker = true }
            } header: {
                Text("Cast")
            }

            Section {
                ForEach(thread.activeClocks, id: \.id) { clock in
                    ClockRow(clock: clock, campaign: campaign)
                }
                Button("New Clock", systemImage: "plus") { showNewClock = true }
            } header: {
                Text("Clocks")
            } footer: {
                Text("Clocks belong to this thread; resolving or deleting the thread removes them.")
            }

            HandoutsSection(handouts: thread.handouts, owner: .thread(thread), campaign: campaign)
            eventsSection
        }
        .formStyle(.grouped)
        .navigationTitle(thread.name)
        .sheet(isPresented: $showCastPicker) {
            CastPickerSheet(thread: thread, campaign: campaign)
        }
        .sheet(isPresented: $showNewClock) {
            NewClockSheet(campaign: campaign, thread: thread)
        }
        .onDisappear {
            thread.syncMentions { id in campaign.allEntityInstances.first { $0.id == id } }
            if modelContext.hasChanges { try? modelContext.save() }
        }
    }

    private var statusBinding: Binding<ThreadStatus> {
        Binding(
            get: { thread.status },
            set: { new in
                modelContext.performUndoable("Change Thread Status") {
                    thread.status = new
                    thread.touch()
                }
            }
        )
    }

    private var descriptionBinding: Binding<String> {
        Binding(
            get: { thread.threadDescription },
            set: { thread.threadDescription = $0; thread.touch() }
        )
    }

    @ViewBuilder
    private var eventsSection: some View {
        let events = thread.linkedEvents.filter { !$0.isArchived }
            .sorted { ($0.startEpochDay ?? .max) < ($1.startEpochDay ?? .max) }
        if !events.isEmpty {
            Section("Advanced By") {
                ForEach(events, id: \.id) { event in
                    Button {
                        router.navigate(to: .event(id: event.id))
                    } label: {
                        HStack {
                            Text(event.name)
                            Spacer()
                            if let day = event.startEpochDay, let cal = campaign.calendarSystem {
                                Text(cal.displayString(forEpochDay: day))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.row)
                }
            }
        }
    }
}

// MARK: - Cast Picker

struct CastPickerSheet: View {
    @Bindable var thread: StoryThread
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List(candidates, id: \.id) { entity in
                Button {
                    modelContext.performUndoable("Add Cast Member") {
                        thread.addCastMember(entity)
                        thread.touch()
                    }
                } label: {
                    HStack {
                        Text(entity.name)
                        Spacer()
                        if thread.cast.contains(where: { $0.id == entity.id }) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            .searchable(text: $searchText)
            .navigationTitle("Add Cast")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }

    private var candidates: [EntityInstance] {
        campaign.allEntityInstances
            .filter { !$0.isArchived }
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
    }
}

// MARK: - Clock List (standalone + thread clocks)

struct ClockListView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showNewClock = false
    @State private var showArchived = false

    var body: some View {
        List {
            let standalone = clocks(threadOwned: false)
            let owned = clocks(threadOwned: true)
            if !standalone.isEmpty {
                Section("Campaign Clocks") {
                    ForEach(standalone, id: \.id) { ClockRow(clock: $0, campaign: campaign) }
                }
            }
            if !owned.isEmpty {
                Section("Thread Clocks") {
                    ForEach(owned, id: \.id) { ClockRow(clock: $0, campaign: campaign, showThread: true) }
                }
            }
        }
        .navigationTitle("Clocks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Clock", systemImage: "plus") { showNewClock = true }
            }
            ToolbarItem {
                Toggle("Archived", systemImage: "archivebox", isOn: $showArchived)
            }
        }
        .sheet(isPresented: $showNewClock) {
            NewClockSheet(campaign: campaign, thread: nil)
        }
        .overlay {
            if campaign.allClocks.filter({ showArchived || !$0.isArchived }).isEmpty {
                EmptyHint(icon: "circle.dotted.circle", title: "No clocks",
                          message: "Progress clocks track looming threats and long efforts.")
            }
        }
    }

    private func clocks(threadOwned: Bool) -> [ProgressClock] {
        campaign.allClocks
            .filter { ($0.thread != nil) == threadOwned && (showArchived || !$0.isArchived) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }
}

// MARK: - Clock Row

struct ClockRow: View {
    @Bindable var clock: ProgressClock
    let campaign: Campaign
    var showThread = false

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 12) {
            ClockFace(clock: clock, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(clock.name)
                HStack(spacing: 6) {
                    Text("\(clock.filledCount)/\(clock.totalSegments)")
                        .font(.caption).foregroundStyle(.secondary)
                    ShareMenu(item: clock, campaign: campaign)
                    if showThread, let thread = clock.thread {
                        Button(thread.name) { router.navigate(to: .thread(id: thread.id)) }
                            .font(.caption)
                            .buttonStyle(.borderless)
                    }
                }
            }
            Spacer()
            if !clock.isComplete {
                Button("✓", action: { tick(.success) })
                    .buttonStyle(.bordered).tint(.green)
                    .help("Tick success")
                Button("✕", action: { tick(.failure) })
                    .buttonStyle(.bordered).tint(.red)
                    .help("Tick failure")
            } else {
                Text("Complete").font(.caption).foregroundStyle(.secondary)
            }
            if clock.filledCount > 0 {
                Button("Back", systemImage: "arrow.uturn.backward") {
                    modelContext.performUndoable("Undo Clock Tick") {
                        clock.undoLastTick()
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove last tick")
            }
        }
        .archiveDeleteMenu(
            recordName: clock.name,
            cascadeNote: "Deletes the clock and its tick history.",
            isArchived: clock.isArchived,
            onArchive: {
                modelContext.performUndoable(clock.isArchived ? "Unarchive Clock" : "Archive Clock") {
                    clock.isArchived.toggle()
                }
            },
            onDelete: {
                modelContext.performUndoable("Delete Clock") {
                    modelContext.delete(clock)
                }
            }
        )
    }

    private func tick(_ fill: SegmentFill) {
        modelContext.performUndoable("Tick Clock") {
            clock.tick(fill)
        }
    }
}

// MARK: - New Clock

struct NewClockSheet: View {
    let campaign: Campaign
    let thread: StoryThread?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var segments = 4

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Stepper("Segments: \(segments)", value: $segments, in: 2...12)
                if let thread {
                    Text("Owned by thread “\(thread.name)”.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Clock")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 300)
        #endif
    }

    private func create() {
        modelContext.performUndoable("Create Clock") {
            let clock = ProgressClock(name: name.trimmingCharacters(in: .whitespaces),
                                      segments: segments, thread: thread)
            clock.campaign = campaign
            modelContext.insert(clock)
        }
        dismiss()
    }
}
