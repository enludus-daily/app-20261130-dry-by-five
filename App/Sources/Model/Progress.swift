import Foundation

/// ベランダの景色（遠くに見えるもの）
enum Scenery: Int, Codable, Sendable, CaseIterable {
    case city, garden, rooftop, seaside, hills
}

/// ベランダ（無料 20・Pro 50）。景色と名前が変わり、21 から先はむずかしい天気
struct Balcony: Identifiable, Equatable, Sendable {
    let index: Int
    var id: Int { index }

    static let freeCount = 20
    static let count = 50

    var scenery: Scenery { Scenery.allCases[index % Scenery.allCases.count] }
    var isPro: Bool { index >= Balcony.freeCount }
    var hard: Bool { isPro }
    var seed: UInt64 { 10_000 + UInt64(index) * 37 }

    var floor: Int { 2 + (index * 7) % 11 }

    var name: String {
        let n = index + 1
        switch scenery {
        case .city: return trf("マンション %d 階", "Apartment, floor %d", floor)
        case .garden: return trf("庭のある家 %d", "House with a yard %d", n)
        case .rooftop: return trf("ビルの屋上 %d", "Rooftop %d", n)
        case .seaside: return trf("海辺の宿 %d", "Seaside inn %d", n)
        case .hills: return trf("山すその家 %d", "Hillside house %d", n)
        }
    }

    static let all: [Balcony] = (0..<count).map { Balcony(index: $0) }
}

/// 遊び方（今日の天気・ベランダ・過去の日）
enum RunKind: Equatable, Sendable {
    case daily(String)
    case balcony(Int)
    case past(String)

    var countsForStreak: Bool {
        if case .daily = self { return true }
        return false
    }
}

struct DayRecord: Codable, Equatable, Sendable {
    var dried: Int
    var total: Int
    var stars: Int
    var score: Int
    var balcony: Int
}

/// 保存するもの（1 日の終わりだけ書く）
struct SaveData: Codable, Equatable, Sendable {
    var streak = 0
    var bestStreak = 0
    var lastDaily: String?
    var days: [String: DayRecord] = [:]
    var balconyStars: [Int: Int] = [:]
    var driedTotal = 0
    var playedTotal = 0
    var tutorialDone = false

    var totalStars: Int { balconyStars.values.reduce(0, +) + days.values.map(\.stars).reduce(0, +) }

    /// 今日の天気を終えたとき。連続日数を進める
    mutating func recordDaily(day: String, yesterday: String, record: DayRecord) -> (streak: Int, newBest: Bool) {
        let already = days[day] != nil
        if let old = days[day], old.score >= record.score {
            // 2 回目以降は良いほうを残す
        } else {
            days[day] = record
        }
        if !already {
            streak = (lastDaily == yesterday || lastDaily == day) ? streak + 1 : 1
            lastDaily = day
        }
        let newBest = streak > bestStreak
        bestStreak = max(bestStreak, streak)
        return (streak, newBest)
    }

    mutating func recordBalcony(_ index: Int, stars: Int) {
        balconyStars[index] = max(balconyStars[index] ?? 0, stars)
    }

    /// 開いたとき：昨日も今日も遊んでいなければ連続は 0
    mutating func refreshStreak(today: String, yesterday: String) {
        if lastDaily != today && lastDaily != yesterday { streak = 0 }
    }

    static func load() -> SaveData {
        guard let data = UserDefaults.standard.data(forKey: "save"),
              let s = try? JSONDecoder().decode(SaveData.self, from: data) else { return SaveData() }
        return s
    }

    func store() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: "save") }
    }
}

enum Days {
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    static func offset(_ date: Date, days: Int, calendar: Calendar = .current) -> String {
        key(calendar.date(byAdding: .day, value: days, to: date) ?? date, calendar: calendar)
    }

    /// "2026-11-30" → 20261130（今日の天気の種）
    static func number(_ key: String) -> Int {
        Int(key.replacingOccurrences(of: "-", with: "")) ?? 0
    }

    /// 今日のベランダ（無料の 20 から日付で選ぶ）
    static func balcony(_ key: String) -> Int {
        let n = number(key)
        return (n % 97 + n / 10_000) % Balcony.freeCount
    }

    static func plan(_ key: String) -> DayPlan {
        DayPlan.make(seed: UInt64(number(key)))
    }

    static func short(_ key: String) -> String {
        let p = key.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return key }
        return Lang.isJapanese ? "\(m)/\(d)" : "\(m)/\(d)"
    }
}
