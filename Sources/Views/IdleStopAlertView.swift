import SwiftData
import SwiftUI

struct IdleStopAlertView: View {
    @Environment(\.locale) private var locale
    let engine: TimerEngine

    @AppStorage(AppSettingsKey.promptForWorkNoteOnStop)
    private var promptForWorkNoteOnStop = AppSettingsDefault.promptForWorkNoteOnStop

    @Query(sort: \TimeLog.startDate) private var allLogs: [TimeLog]
    @Query(sort: \WorkNote.text) private var workNotes: [WorkNote]
    @State private var notes: [String] = []

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)

            Text("タイマーを自動停止しました")
                .font(.title2.bold())

            if !engine.idleStoppedProjectNames.isEmpty {
                Text(engine.idleStoppedProjectNames.joined(
                    separator: L10n.string("list.separator", locale: locale)
                ))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Text("一定時間入力がなかったため、計測を自動的に停止しました。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if promptForWorkNoteOnStop {
                WorkNoteInputView(
                    notes: $notes,
                    workNotes: workNotes,
                    logs: allLogs,
                    projectIDs: projectIDs
                )
            }

            HStack(spacing: 16) {
                Button("閉じる") {
                    saveNotesIfNeeded()
                    engine.dismissIdleNotification()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.large)
                .pointingHandCursor()

                Button("計測を再開") {
                    saveNotesIfNeeded()
                    engine.resumeAfterIdle()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .pointingHandCursor()
            }
            .padding(.top, 4)
        }
        .padding(32)
        .frame(width: 440)
    }

    private func saveNotesIfNeeded() {
        if promptForWorkNoteOnStop && !notes.isEmpty {
            engine.saveWorkNotes(notes)
        } else {
            engine.skipWorkNotes()
        }
    }

    private var projectIDs: Set<UUID> {
        Set(engine.pendingNoteLogs.compactMap { $0.project?.id })
    }
}
