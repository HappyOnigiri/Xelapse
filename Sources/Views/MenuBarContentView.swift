import SwiftData
import SwiftUI

struct MenuBarContentView: View {
    @Environment(\.locale) private var locale
    @Environment(TimerEngine.self) private var engine
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.openWindow) private var openWindow
    @Query(sort: \Project.sortOrder) private var projects: [Project]
    @State private var expandedProjectID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if projects.isEmpty {
                emptyState
            } else {
                projectList
            }
            Divider()
            footer
        }
        .padding(12)
        .frame(width: 320)
        .onChange(of: engine.runningProjectIDs) {
            if let id = expandedProjectID, engine.runningProjectIDs.contains(id) {
                expandedProjectID = nil
            }
        }
    }

    private var emptyState: some View {
        Text("プロジェクトがありません。\n「プロジェクト管理」から追加してください。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var projectList: some View {
        VStack(spacing: 4) {
            ForEach(projects) { project in
                projectRow(project)
            }
        }
    }

    private func projectRow(_ project: Project) -> some View {
        MenuBarProjectRow(
            project: project,
            engine: engine,
            isExpanded: expandedProjectID == project.id,
            onToggleExpanded: {
                withAnimation(.easeInOut(duration: 0.15)) {
                    expandedProjectID = expandedProjectID == project.id ? nil : project.id
                }
            },
            onStartMinutesAgo: { minutes in
                withAnimation(.easeInOut(duration: 0.15)) {
                    expandedProjectID = nil
                }
                startRetroactively(project, minutesAgo: minutes)
            },
            onSpecifyStartDate: {
                withAnimation(.easeInOut(duration: 0.15)) {
                    expandedProjectID = nil
                }
                NSApp.keyWindow?.close()
                engine.showRetroactiveStartPanel(for: project)
            }
        )
    }

    private var footer: some View {
        VStack(spacing: 6) {
            MenuButton("ダッシュボード…", systemImage: MainTab.dashboard.systemImage) {
                open(.dashboard)
            }
            MenuButton("記録…", systemImage: MainTab.records.systemImage) {
                open(.records)
            }
            MenuButton("プロジェクト管理…", systemImage: MainTab.projects.systemImage) {
                open(.projects)
            }
            MenuButton("設定…", systemImage: MainTab.settings.systemImage) {
                open(.settings)
            }
            Divider()
            MenuButton("Xelapse を終了", systemImage: "power") {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    private func open(_ tab: MainTab) {
        NSApp.keyWindow?.close()
        navigation.selectedTab = tab
        openWindow(id: WindowID.main)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func startRetroactively(_ project: Project, minutesAgo: Int) {
        let now = Date()
        let startDate = now.addingTimeInterval(-TimeInterval(minutesAgo * 60))
        let result = engine.startRetroactively(project, at: startDate, now: now)
        guard result != .started else { return }
        let message = result.retroactiveStartErrorMessage(locale: locale)
            ?? L10n.string("タイマーを開始できませんでした。", locale: locale)
        NSApp.keyWindow?.close()
        let alert = NSAlert()
        alert.messageText = L10n.string("開始できません", locale: locale)
        alert.informativeText = message
        alert.addButton(withTitle: L10n.string("OK", locale: locale))
        alert.alertStyle = .warning
        NSApp.activate()
        alert.runModal()
    }
}

private struct MenuButton: View {
    let title: LocalizedStringResource
    let systemImage: String
    let action: () -> Void
    @State private var isHovered = false

    init(_ title: LocalizedStringResource, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 3)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(isHovered ? 0.08 : 0))
        )
        .onHover { isHovered = $0 }
        .pointingHandCursor()
    }
}
