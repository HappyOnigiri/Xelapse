import Foundation
import SwiftData

/// CLI の実行。読み取り専用でストアを開き、問い合わせ結果を JSON か CSV で stdout に出す。
///
/// GUI 起動の前に呼ばれるため、NSApplication・TimerEngine・WorkNoteCatalog には触れない
/// （計測中ログの終了処理や作業内容カタログの書き込みを走らせない）。
@MainActor
enum CLIRunner {
    static func run(_ invocation: CLIInvocation, now: Date = Date()) -> CLIExitCode {
        switch invocation {
        case let .help(subcommand):
            return writeStdout(Data((subcommand.map(CLIHelp.subcommand) ?? CLIHelp.general()).utf8))
        case let .usageError(error, subcommand):
            writeStderr(CLIHelp.usageError(error, subcommand: subcommand))
            return .usageError
        case .run(.doctor):
            return doctor()
        case let .run(command):
            return execute(command, now: now)
        }
    }

    /// stdout に出す内容を、末尾の改行まで含めて返す。
    private typealias Query = @MainActor (ModelContext) throws -> Data

    private static func execute(_ command: CLICommand, now: Date) -> CLIExitCode {
        guard let query = makeQuery(command, now: now) else { return .usageError }

        let store: OpenedStore
        switch openStore() {
        case let .failure(error):
            writeStderr("xelapse: error: \(error.message)\n")
            return .storeUnavailable
        case let .success(opened):
            store = opened
        }

        let data: Data
        do {
            data = try query(store.context)
        } catch let error as CLIUsageError {
            // プロジェクトの指定の誤りは、ストアを開いて照合するまで分からない。
            writeStderr(CLIHelp.usageError(error, subcommand: command.subcommand))
            return .usageError
        } catch is EncodingError {
            writeStderr("xelapse: error: failed to encode the output\n")
            return .internalError
        } catch {
            writeStderr("xelapse: error: failed to read the data store: \(error)\n")
            return .storeUnavailable
        }
        return writeStdout(data)
    }

    /// 実行する問い合わせ。期間の誤りはストアを開く前に stderr へ伝え、nil を返す。
    private static func makeQuery(_ command: CLICommand, now: Date) -> Query? {
        switch command {
        case .projects:
            return { try encodeLine(CLIQuery.projects(in: $0)) }
        case .status:
            let heartbeat = AppSettings().lastHeartbeat
            return { try encodeLine(CLIQuery.status(in: $0, now: now, lastHeartbeat: heartbeat)) }
        case let .logs(arguments):
            guard let range = resolve(arguments, for: .logs, now: now) else { return nil }
            return { try encodeLine(CLIQuery.logs(in: $0, range: range, now: now)) }
        case let .report(arguments):
            guard let range = resolve(arguments, for: .report, now: now) else { return nil }
            return { try encodeLine(CLIQuery.report(in: $0, range: range, now: now)) }
        case let .dailyCSV(arguments):
            guard let range = resolve(arguments.days, for: .dailyCSV, now: now) else { return nil }
            let locale = AppSettings().displayLanguage.locale
            // CSV は改行で終わっているため、そのまま出す。
            return {
                try Data(CLIQuery.dailyCSV(
                    in: $0, range: range, project: arguments.project, now: now, locale: locale
                ).utf8)
            }
        case .doctor:
            preconditionFailure("doctor is handled by run(_:)")
        }
    }

    private static func encodeLine<T: Encodable>(_ value: T) throws -> Data {
        try CLIJSON.encode(value) + Data("\n".utf8)
    }

    private static func resolve(
        _ arguments: CLIDayRangeArguments,
        for subcommand: CLISubcommand,
        now: Date
    ) -> CLIDateRange? {
        switch arguments.resolve(now: now) {
        case let .success(range):
            return range
        case let .failure(error):
            writeStderr(CLIHelp.usageError(error, subcommand: subcommand))
            return nil
        }
    }

    // MARK: - ストア

    struct StoreError: Error {
        let message: String
    }

    /// Context だけを返すと Container が先に解放されうるため、両方を保持する。
    struct OpenedStore {
        let container: ModelContainer
        let context: ModelContext
    }

    /// アプリと同じ既定の構成（名前・モデル）を、保存を許さずに使う。
    static var storeConfiguration: ModelConfiguration {
        ModelConfiguration(allowsSave: false)
    }

    /// 読み取り専用でストアを開く。ファイルが無い場合は、開く操作で新しいストアを作らないよう先に失敗させる。
    static func openStore() -> Result<OpenedStore, StoreError> {
        let configuration = storeConfiguration
        let path = configuration.url.path(percentEncoded: false)
        guard FileManager.default.fileExists(atPath: path) else {
            return .failure(StoreError(
                message: "data store not found at \(path). Launch Xelapse once, "
                    + "or run 'xelapse doctor' to check which container this command reads."
            ))
        }
        do {
            let container = try ModelContainer(for: AppModelSchema.schema, configurations: configuration)
            let context = ModelContext(container)
            context.autosaveEnabled = false
            return .success(OpenedStore(container: container, context: context))
        } catch {
            return .failure(StoreError(message: "cannot open the data store at \(path) read-only: \(error)"))
        }
    }

    // MARK: - 診断

    private static func doctor() -> CLIExitCode {
        let configuration = storeConfiguration
        let storePath = configuration.url.path(percentEncoded: false)
        var output = CLIDoctorOutput(
            executablePath: CommandLine.arguments.first ?? "",
            bundlePath: Bundle.main.bundlePath,
            bundleIdentifier: Bundle.main.bundleIdentifier,
            homeDirectory: NSHomeDirectory(),
            sandboxContainerID: ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"],
            storePath: storePath,
            storeExists: FileManager.default.fileExists(atPath: storePath),
            lastHeartbeat: AppSettings().lastHeartbeat
        )
        // ストアを開く処理がトラップして JSON を出せない場合に備え、解決した場所を先に stderr へ出す。
        writeStderr(
            "xelapse doctor: bundleIdentifier=\(output.bundleIdentifier ?? "nil") "
                + "homeDirectory=\(output.homeDirectory) storePath=\(storePath) "
                + "storeExists=\(output.storeExists); opening the store read-only\n"
        )
        switch openStore() {
        case let .failure(error):
            output.storeError = error.message
        case let .success(store):
            do {
                output.projectCount = try store.context.fetchCount(FetchDescriptor<Project>())
                output.timeLogCount = try store.context.fetchCount(FetchDescriptor<TimeLog>())
                output.storeOpened = true
            } catch {
                output.storeError = "opened the data store but could not read it: \(error)"
            }
        }
        let data: Data
        do {
            data = try encodeLine(output)
        } catch {
            writeStderr("xelapse: error: failed to encode the output\n")
            return .internalError
        }
        guard writeStdout(data) == .success else { return .internalError }
        return output.storeOpened ? .success : .storeUnavailable
    }

    // MARK: - 出力

    /// stdout へ書く。書き込めない記述子につながっている場合などに Objective-C 例外で落ちないよう
    /// エラーを返す API を使い、stderr に伝えて終了コード 1 にする。
    private static func writeStdout(_ data: Data) -> CLIExitCode {
        do {
            try FileHandle.standardOutput.write(contentsOf: data)
            return .success
        } catch {
            writeStderr("xelapse: error: failed to write the output: \(error)\n")
            return .internalError
        }
    }

    /// stderr へ書く。stderr にも書けない場合は伝える先がないため無視する。
    private static func writeStderr(_ text: String) {
        try? FileHandle.standardError.write(contentsOf: Data(text.utf8))
    }
}
