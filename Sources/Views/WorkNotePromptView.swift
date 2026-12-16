import SwiftData
import SwiftUI

struct WorkNotePromptView: View {
    @Environment(\.locale) private var locale
    let engine: TimerEngine
    @Query(sort: \TimeLog.startDate) private var allLogs: [TimeLog]
    @Query(sort: \WorkNote.text) private var workNotes: [WorkNote]
    @State private var notes: [String] = []

    var body: some View {
        VStack(spacing: 20) {
            Text("作業内容を記録")
                .font(.title2.bold())

            if !projectNames.isEmpty {
                Text(projectNames.joined(separator: L10n.string("list.separator", locale: locale)))
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            WorkNoteInputView(
                notes: $notes,
                workNotes: workNotes,
                logs: allLogs,
                projectIDs: projectIDs
            )

            HStack(spacing: 16) {
                Button("スキップ") {
                    engine.skipWorkNotes()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.large)
                .pointingHandCursor()

                Button("保存") {
                    engine.saveWorkNotes(notes)
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .pointingHandCursor()
            }
            .padding(.top, 4)
        }
        .padding(32)
        .frame(width: 440)
    }

    private var projectNames: [String] {
        Array(Set(engine.pendingNoteLogs.compactMap { $0.project?.name })).sorted()
    }

    private var projectIDs: Set<UUID> {
        Set(engine.pendingNoteLogs.compactMap { $0.project?.id })
    }
}
