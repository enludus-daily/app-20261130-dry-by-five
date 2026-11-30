import Foundation

// 洗濯物を守る 1 日の決まり（画面から切り離してテストする）。
// 時間は 9:00 からの分（0〜480）。1 分ずつ進める。数字は Python の試作で 200〜300 日を回して決めた（README「うれしい・怖いを数字で」）。

/// 決まった乱数（SplitMix64）。日付とベランダから毎回同じ天気を作る
struct SeededRandom: Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// lo...hi（両端を含む）
    mutating func int(_ lo: Int, _ hi: Int) -> Int {
        lo + Int(next() % UInt64(hi - lo + 1))
    }

    /// 0..<1
    mutating func unit() -> Double {
        Double(next() >> 11) / Double(UInt64(1) << 53)
    }
}

enum Rules {
    /// 9:00〜17:00
    static let dayLength = 480
    static let startSun = 14
    /// お日さまの光は 5 分ごとに 1、1 枚乾くと 3
    static let sunEvery = 5
    static let dryBonus = 3
    static let cloudWidth = 1.4
    static let rainUse = 0.5
    static let fanDrain = 3.0
    static let fanPush = 0.08
    static let fanBoost = 0.35
    static let umbrellaShade = 0.78
    static let cloudShade = 0.3
    static let buildingShade = 0.5
    static let rain = 1.2
    static let insideRate = 0.4
    /// 鳥は見えてから 20 分で真上に来る
    static let birdFlight = 20
    static let pollenLength = 40
    static let pollenWidth = 3
    /// 突風の 30 分前から風の線を見せる
    static let gustWarning = 30
    static let takeIns = 1

    /// 日なたの強さ（9:00 で 0.69、13:00 で 1、17:00 で 0.69）
    static func sun(_ minute: Int) -> Double {
        0.55 + 0.45 * sin(Double.pi * Double(minute + 60) / 600)
    }

    static func clock(_ minute: Int) -> String {
        let m = max(0, min(dayLength, minute)) + 9 * 60
        return String(format: "%d:%02d", m / 60, m % 60)
    }
}

/// 洗濯物の種類：乾くのに要る量と、風への強さ（突風の強さがこれより大きいと飛ぶ）
enum Garment: Int, CaseIterable, Codable, Sendable {
    case socks, shirt, towel, sheet, pants

    var need: Double {
        switch self {
        case .socks: 150
        case .shirt: 210
        case .towel: 270
        case .sheet: 330
        case .pants: 240
        }
    }

    var grip: Int {
        switch self {
        case .socks: 1
        case .shirt: 2
        case .towel: 3
        case .sheet: 2
        case .pants: 3
        }
    }

    var name: String {
        switch self {
        case .socks: tr("くつした", "Socks")
        case .shirt: tr("シャツ", "Shirt")
        case .towel: tr("タオル", "Towel")
        case .sheet: tr("シーツ", "Sheet")
        case .pants: tr("ズボン", "Pants")
        }
    }
}

/// 置ける道具（物干しざおの上の枠に 1 つ）
enum Tool: Int, CaseIterable, Codable, Sendable {
    case umbrella, scarecrow, fan

    var cost: Int {
        switch self {
        case .umbrella: 5
        case .scarecrow: 6
        case .fan: 10
        }
    }

    var name: String {
        switch self {
        case .umbrella: tr("傘", "Umbrella")
        case .scarecrow: tr("かかし", "Scarecrow")
        case .fan: tr("扇風機", "Fan")
        }
    }

    var role: String {
        switch self {
        case .umbrella: tr("雨を防ぐ。日陰で乾きが遅い", "Blocks rain, but shade slows drying")
        case .scarecrow: tr("となりの列まで鳥を追う", "Scares birds off 3 columns")
        case .fan: tr("雲を散らし、花粉を飛ばし、乾きを早める", "Breaks clouds, blows pollen, dries faster")
        }
    }
}

/// 下の道具の列で選ぶもの
enum TrayItem: Hashable, Sendable {
    case tool(Tool)
    case pin
    case takeIn

    static let all: [TrayItem] = [.tool(.umbrella), .tool(.scarecrow), .tool(.fan), .pin, .takeIn]

    static let pinCost = 3

    var cost: Int {
        switch self {
        case .tool(let t): t.cost
        case .pin: TrayItem.pinCost
        case .takeIn: 0
        }
    }

    var name: String {
        switch self {
        case .tool(let t): t.name
        case .pin: tr("洗濯ばさみ", "Clothespin")
        case .takeIn: tr("取り込む", "Bring in")
        }
    }

    var key: String {
        switch self {
        case .tool(.umbrella): "umbrella"
        case .tool(.scarecrow): "scarecrow"
        case .tool(.fan): "fan"
        case .pin: "pin"
        case .takeIn: "takein"
        }
    }
}

struct CloudPlan: Equatable, Sendable {
    var start: Int
    var speed: Double
    var water: Double
}

struct BirdPlan: Equatable, Sendable {
    /// 見えた時刻。真上に来るのは start + 20
    var start: Int
    var column: Int
    var hit: Int { start + Rules.birdFlight }
}

struct PollenPlan: Equatable, Sendable {
    var start: Int
    var first: Int
}

struct GustPlan: Equatable, Sendable {
    var time: Int
    /// 0〜3。洗濯物の grip より大きいと飛ぶ
    var strength: Int
}

/// 1 日の天気と、干した洗濯物（日付とベランダから決まる）
struct DayPlan: Equatable, Sendable {
    var seed: UInt64
    var garments: [Garment]
    /// 列ごとの建物の影（始め, 終わり）
    var shade: [ClosedRange<Int>?]
    var clouds: [CloudPlan]
    var birds: [BirdPlan]
    var pollen: [PollenPlan]
    var gust: GustPlan

    var columns: Int { garments.count }

    /// 試作（scripts の Python）と同じ順に乱数を引く。むずかしい天気は最後に雲と鳥を足す
    static func make(seed: UInt64, hard: Bool = false) -> DayPlan {
        var r = SeededRandom(seed: seed &* 7919 &+ 17)
        let n = r.int(6, 8)
        let kinds = Garment.allCases
        let garments = (0..<n).map { _ in kinds[r.int(0, kinds.count - 1)] }
        let side = r.int(0, 2)
        let shade: [ClosedRange<Int>?] = (0..<n).map { c in
            if side == 0 && c < 2 { return 0...119 }
            if side == 1 && c >= n - 2 { return 360...479 }
            return nil
        }
        var clouds: [CloudPlan] = []
        for _ in 0..<r.int(2, 4) {
            let t = r.int(20, 400)
            let speed = 0.045 * (0.8 + 0.4 * r.unit())
            let water = Double(r.int(60, 110))
            clouds.append(CloudPlan(start: t, speed: speed, water: water))
        }
        var birds: [BirdPlan] = []
        for _ in 0..<r.int(1, 3) {
            let t = r.int(30, 440)
            birds.append(BirdPlan(start: t, column: r.int(0, n - 1)))
        }
        var pollen: [PollenPlan] = []
        for _ in 0..<r.int(1, 2) {
            let t = r.int(40, 400)
            pollen.append(PollenPlan(start: t, first: r.int(0, max(0, n - 3))))
        }
        let strengths = [1, 1, 1, 1, 1, 2, 3]
        let s = strengths[r.int(0, strengths.count - 1)]
        let gust = GustPlan(time: r.int(120, 420), strength: s)
        if hard {
            clouds.append(CloudPlan(start: r.int(60, 380), speed: 0.05, water: Double(r.int(80, 120))))
            birds.append(BirdPlan(start: r.int(60, 400), column: r.int(0, n - 1)))
        }
        clouds.sort { $0.start < $1.start }
        birds.sort { $0.start < $1.start }
        return DayPlan(seed: seed, garments: garments, shade: shade, clouds: clouds, birds: birds, pollen: pollen, gust: gust)
    }
}

/// 天気予報の 1 行
struct Forecast: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable { case cloud, bird(Int), pollen(Int), gust(Int) }
    var id: String
    var time: Int
    var kind: Kind
}

extension DayPlan {
    var forecast: [Forecast] {
        var f: [Forecast] = []
        for (i, c) in clouds.enumerated() { f.append(Forecast(id: "c\(i)", time: c.start, kind: .cloud)) }
        for (i, b) in birds.enumerated() { f.append(Forecast(id: "b\(i)", time: b.start, kind: .bird(b.column))) }
        for (i, p) in pollen.enumerated() { f.append(Forecast(id: "p\(i)", time: p.start, kind: .pollen(p.first))) }
        if gust.strength >= 1 { f.append(Forecast(id: "g", time: gust.time, kind: .gust(gust.strength))) }
        return f.sorted { $0.time < $1.time }
    }
}

struct CloudState: Equatable, Sendable {
    var x: Double
    var water: Double
    var speed: Double
    var start: Int
    var active = false
    var gone = false
    var maxWater: Double
}

/// 1 分の間に起きたこと（音・振動・文字を出すため）
enum SimEvent: Equatable, Sendable {
    case dried(Int)
    case rainStarted(Int)
    case pooped(Int)
    case scared(Int)
    case flew(Int)
    case pollened(Int)
    case cloudGone
    case gustPassed
}

/// 1 日の進み（状態はすべてここ。画面はこれを読むだけ）
struct Sim: Equatable, Sendable {
    var plan: DayPlan
    var minute = 0
    var progress: [Double]
    var flown: [Bool]
    var pollened: [Bool]
    var inside: [Bool]
    var rewashed: [Int]
    var wetNow: [Bool]
    var tools: [Tool?]
    var pins: [Bool]
    var sun: Int
    var takeInsLeft = Rules.takeIns
    var clouds: [CloudState]
    /// のんびり（Pro）：雨が弱い
    var relaxed = false

    init(plan: DayPlan, relaxed: Bool = false, sun: Int = Rules.startSun) {
        self.plan = plan
        let n = plan.columns
        progress = Array(repeating: 0, count: n)
        flown = Array(repeating: false, count: n)
        pollened = Array(repeating: false, count: n)
        inside = Array(repeating: false, count: n)
        rewashed = Array(repeating: 0, count: n)
        wetNow = Array(repeating: false, count: n)
        tools = Array(repeating: nil, count: n)
        pins = Array(repeating: false, count: n)
        self.sun = sun
        self.relaxed = relaxed
        clouds = plan.clouds.map { CloudState(x: Double(n) + 0.7, water: $0.water, speed: $0.speed, start: $0.start, maxWater: $0.water) }
    }

    var columns: Int { plan.columns }
    var finished: Bool { minute >= Rules.dayLength }

    func need(_ c: Int) -> Double { plan.garments[c].need }
    func isDry(_ c: Int) -> Bool { !flown[c] && progress[c] >= need(c) }
    func ratio(_ c: Int) -> Double { min(1, progress[c] / need(c)) }

    // MARK: 置く

    func canAfford(_ item: TrayItem) -> Bool { sun >= item.cost }

    /// 置けるか（置けない理由は画面が出す）
    func canApply(_ item: TrayItem, at c: Int) -> Bool {
        guard c >= 0, c < columns, !finished else { return false }
        switch item {
        case .tool:
            return tools[c] == nil && canAfford(item)
        case .pin:
            return !pins[c] && !flown[c] && !inside[c] && canAfford(item)
        case .takeIn:
            return takeInsLeft > 0 && !inside[c] && !flown[c]
        }
    }

    @discardableResult
    mutating func apply(_ item: TrayItem, at c: Int) -> Bool {
        guard canApply(item, at: c) else { return false }
        sun -= item.cost
        switch item {
        case .tool(let t): tools[c] = t
        case .pin: pins[c] = true
        case .takeIn:
            inside[c] = true
            takeInsLeft -= 1
        }
        return true
    }

    /// 道具を外す（半分戻る）
    @discardableResult
    mutating func remove(at c: Int) -> Bool {
        guard c >= 0, c < columns, let t = tools[c], !finished else { return false }
        tools[c] = nil
        sun += t.cost / 2
        return true
    }

    // MARK: 進める

    /// いま列の上にある雲の重なり（0〜1）
    func cover() -> [Double] {
        var cover = Array(repeating: 0.0, count: columns)
        for cl in clouds where cl.active && !cl.gone {
            let lo = cl.x - Rules.cloudWidth / 2, hi = cl.x + Rules.cloudWidth / 2
            for c in 0..<columns {
                let ov = max(0, min(hi, Double(c + 1)) - max(lo, Double(c)))
                if ov > 0 { cover[c] = max(cover[c], ov) }
            }
        }
        return cover
    }

    func fanNear(_ c: Int) -> Bool {
        (max(0, c - 1)...min(columns - 1, c + 1)).contains { tools[$0] == .fan }
    }

    func scarecrowNear(_ c: Int) -> Bool {
        (max(0, c - 1)...min(columns - 1, c + 1)).contains { tools[$0] == .scarecrow }
    }

    /// 1 分進める
    @discardableResult
    mutating func step() -> [SimEvent] {
        guard !finished else { return [] }
        let t = minute
        let n = columns
        var events: [SimEvent] = []
        // 雲
        var cover = Array(repeating: 0.0, count: n)
        for i in clouds.indices where !clouds[i].gone {
            if t >= clouds[i].start { clouds[i].active = true }
            guard clouds[i].active else { continue }
            clouds[i].x -= clouds[i].speed
            let lo = clouds[i].x - Rules.cloudWidth / 2, hi = clouds[i].x + Rules.cloudWidth / 2
            var fanned = false
            for c in 0..<n {
                let ov = max(0, min(hi, Double(c + 1)) - max(lo, Double(c)))
                if ov > 0 {
                    cover[c] = max(cover[c], ov)
                    clouds[i].water -= ov * Rules.rainUse
                    if tools[c] == .fan { fanned = true }
                }
            }
            if fanned {
                clouds[i].water -= Rules.fanDrain
                clouds[i].x += Rules.fanPush
            }
            if clouds[i].water <= 0 || hi < 0 || lo > Double(n + 1) {
                clouds[i].gone = true
                events.append(.cloudGone)
            }
        }
        // 乾く・濡れる
        let rain = relaxed ? Rules.rain * 0.6 : Rules.rain
        for c in 0..<n {
            if flown[c] { continue }
            let req = self.need(c)
            if inside[c] {
                progress[c] = min(req, progress[c] + Rules.insideRate)
                wetNow[c] = false
                continue
            }
            var s = Rules.sun(t)
            if let sh = plan.shade[c], sh.contains(t) { s *= Rules.buildingShade }
            if tools[c] == .umbrella { s *= Rules.umbrellaShade }
            if cover[c] > 0 { s *= Rules.cloudShade }
            var rate = s
            if tools[c] == .fan { rate += Rules.fanBoost }
            for d in [-1, 1] where c + d >= 0 && c + d < n && tools[c + d] == .fan {
                rate += Rules.fanBoost / 2
            }
            let raining = cover[c] > 0.3 && tools[c] != .umbrella
            if raining {
                rate -= rain * cover[c]
                if !wetNow[c] { events.append(.rainStarted(c)) }
            }
            wetNow[c] = raining
            let before = progress[c]
            progress[c] = max(0, min(req, progress[c] + rate))
            if before < req && progress[c] >= req {
                sun += Rules.dryBonus
                events.append(.dried(c))
            }
        }
        // 鳥
        for b in plan.birds where b.hit == t {
            let c = b.column
            if flown[c] || inside[c] { continue }
            if scarecrowNear(c) {
                events.append(.scared(c))
                continue
            }
            progress[c] = 0
            rewashed[c] += 1
            events.append(.pooped(c))
        }
        // 花粉
        for p in plan.pollen where p.start <= t && t < p.start + Rules.pollenLength {
            for c in p.first..<min(n, p.first + Rules.pollenWidth) {
                if inside[c] || flown[c] || fanNear(c) || pollened[c] { continue }
                pollened[c] = true
                events.append(.pollened(c))
            }
        }
        // 突風
        if t == plan.gust.time {
            for c in 0..<n where !inside[c] && !flown[c] && !pins[c] && plan.garments[c].grip < plan.gust.strength {
                flown[c] = true
                events.append(.flew(c))
            }
            events.append(.gustPassed)
        }
        if t % Rules.sunEvery == Rules.sunEvery - 1 { sun += 1 }
        minute += 1
        return events
    }

    mutating func runToEnd(_ policy: (Sim) -> [(TrayItem, Int)] = { _ in [] }) {
        while !finished {
            for (item, c) in policy(self) { apply(item, at: c) }
            step()
        }
    }

    // MARK: 結果

    var driedCount: Int { (0..<columns).filter { isDry($0) }.count }
    var flownCount: Int { flown.filter { $0 }.count }
    var pollenCount: Int { (0..<columns).filter { isDry($0) && pollened[$0] }.count }
    var rewashCount: Int { rewashed.filter { $0 > 0 }.count }

    /// 星：全部乾いて花粉が 1 枚以下で 3、8 割で 2、半分で 1
    var stars: Int {
        let d = Double(driedCount) / Double(max(1, columns))
        if driedCount == columns && pollenCount <= 1 { return 3 }
        if d >= 0.8 { return 2 }
        if d >= 0.5 { return 1 }
        return 0
    }

    /// ふかふか点：乾いた 1 枚 100、花粉なし +30、飛ばなかった +10
    var score: Int {
        var s = 0
        for c in 0..<columns {
            if isDry(c) { s += 100 + (pollened[c] ? 0 : 30) }
            if !flown[c] { s += 10 }
        }
        return s
    }
}

/// 自動の解き手（テスト・ヒント・デモ）
enum Solver {
    /// 上手な置き方：雲が来る 40 分前に右端へ扇風機、鳥の 25 分前にかかし、突風の 90 分前に洗濯ばさみ
    static func good(pins: Bool = true) -> (Sim) -> [(TrayItem, Int)] {
        { sim in
            var acts: [(TrayItem, Int)] = []
            let n = sim.columns, t = sim.minute
            let tools = sim.tools
            for cl in sim.clouds where !cl.gone && cl.start - 40 <= t {
                if tools[n - 1] == nil {
                    acts.append((.tool(.fan), n - 1))
                } else if tools[n - 1] != .fan && tools[n - 2] == nil {
                    acts.append((.tool(.fan), n - 2))
                }
            }
            for b in sim.plan.birds where b.start - 25 <= t && t <= b.hit - 1 {
                let c = b.column
                if !sim.scarecrowNear(c) {
                    for k in [c, c - 1, c + 1] where k >= 0 && k < n && tools[k] == nil {
                        acts.append((.tool(.scarecrow), k))
                        break
                    }
                }
            }
            let g = sim.plan.gust
            if pins && t >= g.time - 90 {
                for c in 0..<n where sim.plan.garments[c].grip < g.strength && !sim.pins[c] {
                    acts.append((.pin, c))
                }
            }
            return acts
        }
    }

    /// 傘を全部の列に置く
    static func umbrellas(_ sim: Sim) -> [(TrayItem, Int)] {
        (0..<sim.columns).map { (TrayItem.tool(.umbrella), $0) }
    }

    /// いまのヒント：上手な置き方の次の 1 手（なければ nil）
    static func hint(_ sim: Sim) -> (TrayItem, Int)? {
        var look = sim
        look.sun = 999
        // 少し先まで見て、最初に置くべきものを探す
        for ahead in 0...Rules.dayLength {
            look.minute = min(Rules.dayLength - 1, sim.minute + ahead)
            if let first = good()(look).first(where: { sim.canApply($0.0, at: $0.1) || sim.tools[$0.1] == nil }) {
                return first
            }
        }
        return nil
    }
}
