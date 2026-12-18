import SwiftData

/// アプリと CLI が同じ構成でストアを開くためのモデル一覧。
///
/// 片方だけにモデルを足すと、CLI が読み取り専用でストアを開いたときに
/// スキーマが食い違って読み込みに失敗するため、ここで一元管理する。
enum AppModelSchema {
    static var schema: Schema {
        Schema([Project.self, TimeLog.self, WorkNote.self, ActiveSession.self])
    }
}
