import Foundation

/// CLI の日付オプション（YYYY-MM-DD）が表す、日本時間の暦日。
struct CLIDay: Equatable, Comparable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    /// `YYYY-MM-DD` を厳密に解釈する。存在しない日付（2025-02-30 など）は nil。
    static func parse(_ text: String) -> CLIDay? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else {
            return nil
        }
        let candidate = CLIDay(year: year, month: month, day: day)
        // Calendar.date(from:) は 13 月や 2/30 を繰り上げて解釈するため、往復して一致するかで検証する。
        guard let start = candidate.startDate, CLIDay(containing: start) == candidate else { return nil }
        return candidate
    }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// 指定時刻が属する日本時間の暦日。
    init(containing date: Date) {
        let components = Calendar.jst.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 0, month: components.month ?? 0, day: components.day ?? 0)
    }

    /// この日の 0:00（JST）。
    var startDate: Date? {
        Calendar.jst.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// 翌日の 0:00（JST）。夏時間の切り替え日（1948 年など）でも暦日の終端を使い、翌日にはみ出さない。
    var nextStartDate: Date? {
        startDate.flatMap { Calendar.jst.dateInterval(of: .day, for: $0)?.end }
    }

    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (lhs: CLIDay, rhs: CLIDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// --from / --to の指定。省略された側は実行時刻から補う。
struct CLIDayRangeArguments: Equatable, Sendable {
    var from: CLIDay?
    var to: CLIDay?

    /// 省略値を補い、日本時間の日付境界で区切った期間にする。
    ///
    /// - 両方省略: 今日 1 日
    /// - --from だけ: --from から今日まで
    /// - --to だけ: --to の 1 日
    func resolve(now: Date) -> Result<CLIDateRange, CLIUsageError> {
        let today = CLIDay(containing: now)
        let fromDay: CLIDay
        let toDay: CLIDay
        switch (from, to) {
        case (nil, nil):
            fromDay = today
            toDay = today
        case let (from?, nil):
            fromDay = from
            toDay = today
        case let (nil, to?):
            fromDay = to
            toDay = to
        case let (from?, to?):
            fromDay = from
            toDay = to
        }
        guard fromDay <= toDay else {
            return .failure(CLIUsageError(message: "--from (\(fromDay)) is after --to (\(toDay))"))
        }
        guard let start = fromDay.startDate, let end = toDay.nextStartDate else {
            return .failure(CLIUsageError(message: "date out of range"))
        }
        return .success(CLIDateRange(fromDay: fromDay, toDay: toDay, range: start...end))
    }
}

/// 解決済みの期間。`range` の上限は --to の翌日 0:00（JST）。
struct CLIDateRange: Equatable, Sendable {
    let fromDay: CLIDay
    let toDay: CLIDay
    let range: ClosedRange<Date>
}

/// 引数の誤り。使い方とともに stderr へ出す。
struct CLIUsageError: Error, Equatable, Sendable {
    let message: String
}
