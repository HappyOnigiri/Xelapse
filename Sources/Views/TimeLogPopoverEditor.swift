import SwiftData
import SwiftUI

struct TimeLogPopoverEditor: View {
    @Environment(\.locale) private var locale
    let log: TimeLog
    let projects: [Project]
    let onSave: (Project, Date, Date, [String]) -> Void
    let onDelete: (TimeLog) -> Void
    let onDismiss: () -> Void

    @Query(sort: \TimeLog.startDate) private var allLogs: [TimeLog]
    @Query(sort: \WorkNote.text) private var workNotes: [WorkNote]
    @State private var selectedProjectID: UUID?
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var notes: [String]
    @FocusState private var startFocused: Bool

    init(log: TimeLog, projects: [Project],
         onSave: @escaping (Project, Date, Date, [String]) -> Void,
         onDelete: @escaping (TimeLog) -> Void,
         onDismiss: @escaping () -> Void) {
        self.log = log
        self.projects = projects
        self.onSave = onSave
        self.onDelete = onDelete
        self.onDismiss = onDismiss
        _selectedProjectID = State(initialValue: log.project?.id)
        _startDate = State(initialValue: log.startDate)
        _endDate = State(initialValue: log.endDate ?? log.startDate.addingTimeInterval(3600))
        _notes = State(initialValue: log.notes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("プロジェクト", selection: $selectedProjectID) {
                ForEach(projects) { project in
                    Text(project.name).tag(UUID?.some(project.id))
                }
            }
            .labelsHidden()
            .pointingHandCursor()

            HStack(spacing: 6) {
                TimeInputField(date: $startDate, referenceDate: startDate)
                    .focused($startFocused)
                Text("〜")
                    .foregroundStyle(.secondary)
                TimeInputField(date: $endDate, referenceDate: endDate)
                Spacer()
                Text(DurationFormatter.string(from: endDate.timeIntervalSince(startDate), locale: locale))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .onChange(of: startDate) { _, newValue in
                if endDate < newValue { endDate = newValue }
            }
            .onChange(of: endDate) { _, newValue in
                if newValue < startDate { endDate = startDate }
            }

            WorkNoteInputView(
                notes: $notes,
                workNotes: workNotes,
                logs: allLogs,
                projectIDs: selectedProjectID.map { Set([$0]) } ?? []
            )

            HStack {
                Button("削除", role: .destructive) {
                    onDismiss()
                    onDelete(log)
                }
                .pointingHandCursor()
                Spacer()
                Button("保存") {
                    if let project = projects.first(where: { $0.id == selectedProjectID }) {
                        onSave(project, startDate, endDate, notes)
                    }
                    onDismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .pointingHandCursor()
                .disabled(selectedProjectID == nil)
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { startFocused = true }
    }
}
