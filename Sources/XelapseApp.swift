import SwiftData
import SwiftUI

/// 実行ファイルのエントリポイント。
///
/// 第 1 引数が CLI のサブコマンドかヘルプの語なら、GUI を起動せず読み取り専用の CLI として終える。
/// 重複起動ガード・作業内容カタログの書き込み・計測中ログの終了処理（いずれも XelapseApp 側）より
/// 前で分岐するため、CLI はアプリの状態を変えない。それ以外の引数は従来どおり GUI として起動する。
@main
enum XelapseEntry {
    @MainActor
    static func main() {
        // テストホストとして起動された場合は、引数にかかわらず CLI に入らない。
        let isTestHost = ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
        if !isTestHost, let invocation = CLIParser.parse(Array(CommandLine.arguments.dropFirst())) {
            exit(CLIRunner.run(invocation).rawValue)
        }
        XelapseApp.main()
    }
}

/// メニューバー常駐のタイムトラッキングアプリ。
struct XelapseApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self)
    private var appDelegate
    @AppStorage(AppSettingsKey.displayLanguage)
    private var displayLanguage = AppSettingsDefault.displayLanguage
    @State private var engine = TimerEngine()
    @State private var activeTimeTracker = ActiveTimeTracker()
    @State private var navigation = AppNavigation()
    private let container: ModelContainer

    init() {
        // テストホストとして起動されたか。
        //
        // `xcodebuild test` はアプリ本体をプロセス起動してテストバンドルを注入するため、
        // 通常起動と同じ初期化が走ってしまう。実アプリと同じサンドボックスコンテナで動く以上、
        // 既定のストアを開けば本番データを壊す（起動時の孤児ログ整理が計測中ログを潰す）。
        // ストアは in-memory にする。
        let isTestHost = ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil

        if !isTestHost,
           let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
            exit(0)
        }

        do {
            container = try ModelContainer(
                for: AppModelSchema.schema,
                configurations: ModelConfiguration(isStoredInMemoryOnly: isTestHost)
            )
#if SCREENSHOT_BUILD
            try ScreenshotSampleData.replaceAll(
                in: container.mainContext,
                language: AppSettings().displayLanguage.resolved()
            )
#endif
            try WorkNoteCatalog.bootstrap(in: container.mainContext)
        } catch {
            fatalError("ModelContainer の生成に失敗しました: \(error)")
        }
    }

    var body: some Scene {
        // `isInserted:` は付けない。挿入状態をバインディングで管理する形にすると
        // MenuBarExtra が常駐シーンとして扱われず、ポップオーバーやメインウィンドウを
        // 閉じた時点でアプリが終了してメニューバーから消える。
        MenuBarExtra {
            MenuBarContentView()
                .environment(engine)
                .environment(navigation)
                .environment(\.locale, displayLanguage.locale)
                .modelContainer(container)
        } label: {
            Image(nsImage: MenuBarIcon.image(forColorHexes: engine.runningColorHexes))
                .accessibilityLabel(
                    engine.isAnyRunning
                        ? L10n.string("測定中", locale: displayLanguage.locale)
                        : L10n.string("全停止中", locale: displayLanguage.locale)
                )
                .onAppear {
                    engine.configure(context: container.mainContext)
                    activeTimeTracker.configure(context: container.mainContext)
                }
        }
        .menuBarExtraStyle(.window)

        Window("Xelapse", id: WindowID.main) {
            MainWindowView()
                .environment(engine)
                // 設定画面のバックアップ復元がアクティブ時間の記録を止めるため、ここでも注入する。
                .environment(activeTimeTracker)
                .environment(navigation)
                .environment(\.locale, displayLanguage.locale)
                .modelContainer(container)
        }
        .defaultSize(width: 720, height: 560)
    }
}
