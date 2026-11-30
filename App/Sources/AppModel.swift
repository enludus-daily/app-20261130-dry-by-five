import Foundation
import Observation
import SwiftUI

enum Screen: Equatable { case home, play }

enum Sheet: String, Identifiable {
    case result, balconies, days, settings, paywall, howto
    var id: String { rawValue }
}

/// 1 日の進み方
enum Phase: Equatable {
    /// 9:00 前。道具を置いて「干す」を待つ
    case setup
    case running
    case paused
    /// 17:00。結果
    case done
}

/// ベランダの上に浮かぶ文字
struct Pop: Identifiable, Equatable {
    let id = UUID()
    var column: Int
    var text: String
    var good: Bool
    var born: Int
}

struct DayResult: Equatable {
    var dried: Int
    var total: Int
    var stars: Int
    var score: Int
    var flown: Int
    var pollen: Int
    var rewashed: Int
    var kind: RunKind
    var streak: Int
    var newBest: Bool
    var counts: Bool
}

@MainActor
@Observable
final class AppModel {
    // 保存
    var save: SaveData
    private let persists: Bool
    var onboarded: Bool { didSet { if persists { UserDefaults.standard.set(onboarded, forKey: "onboarded") } } }
    var soundOn: Bool { didSet { if persists { UserDefaults.standard.set(soundOn, forKey: "soundOn") } } }
    var hapticsOn: Bool { didSet { if persists { UserDefaults.standard.set(hapticsOn, forKey: "hapticsOn") } } }
    /// のんびり（Pro）：雨が弱い
    var relaxed: Bool { didSet { if persists { UserDefaults.standard.set(relaxed, forKey: "relaxed") } } }
    /// 服の柄（Pro）：0 無地・1 ストライプ・2 チェック・3 花柄
    var pattern: Int { didSet { if persists { UserDefaults.standard.set(pattern, forKey: "pattern") } } }
    var lastPaywallDay: String? { didSet { if persists { UserDefaults.standard.set(lastPaywallDay, forKey: "lastPaywallDay") } } }

    // 画面
    var screen: Screen = .home
    var activeSheet: Sheet?
    var onboardingPage = 0
    /// 撮影中（動きを止める）
    var still = false
    /// UI テスト：1 日を一気に進め、こまを描き直さない
    var calm = false
    var reduceMotion = false
    var now: Date
    let calendar = Calendar.current

    // 課金
    let purchases: PurchaseStore
    var isPro = false
    var forcePro = false

    // 1 日
    var run: RunKind = .balcony(0)
    var balcony = Balcony(index: 0)
    var sim: Sim
    var phase: Phase = .setup
    var speed = 1
    var selected: TrayItem? = .tool(.fan)
    var pops: [Pop] = []
    var banner: String?
    var hintColumn: Int?
    var result: DayResult?
    /// 飛んだ服（列 → 飛んだ時刻）
    var flewAt: [Int: Int] = [:]
    /// 雨・ふんを受けた時刻（揺らすため）
    var hitAt: [Int: Int] = [:]
    /// 置いた時刻（弾ませるため）
    var placedAt: [Int: Int] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var carry = 0.0

    // 手応え（振動のきっかけ）
    var pressTick = 0
    var placeTick = 0
    var dryTick = 0
    var badTick = 0
    var doneTick = 0
    var bellTick = 0

    init(persists: Bool = true, now: Date = Date()) {
        self.persists = persists
        self.now = now
        let d = UserDefaults.standard
        if persists {
            save = SaveData.load()
            onboarded = d.bool(forKey: "onboarded")
            soundOn = d.object(forKey: "soundOn") as? Bool ?? true
            hapticsOn = d.object(forKey: "hapticsOn") as? Bool ?? true
            relaxed = d.bool(forKey: "relaxed")
            pattern = d.integer(forKey: "pattern")
            lastPaywallDay = d.string(forKey: "lastPaywallDay")
        } else {
            save = SaveData()
            onboarded = false
            soundOn = true
            hapticsOn = true
            relaxed = false
            pattern = 0
            lastPaywallDay = nil
        }
        let bundle = Bundle.main.bundleIdentifier ?? "com.enludus.daily.023"
        let pro = ProductID.pro(bundleID: bundle)
        purchases = PurchaseStore(productIDs: [pro], proProductIDs: [pro])
        sim = Sim(plan: DayPlan.make(seed: 1))
        save.refreshStreak(today: today, yesterday: yesterday)
    }

    // MARK: 日付

    var today: String { Days.key(now, calendar: calendar) }
    var yesterday: String { Days.offset(now, days: -1, calendar: calendar) }
    var playedToday: Bool { save.days[today] != nil }
    var todayBalcony: Balcony { Balcony(index: Days.balcony(today)) }
    var todayPlan: DayPlan { Days.plan(today) }

    var pro: Bool { isPro || forcePro }

    func syncPro() { isPro = purchases.entitlements.isPro }

    // MARK: 始める

    func startDaily() {
        press()
        start(plan: todayPlan, balcony: todayBalcony, run: .daily(today))
    }

    func startBalcony(_ b: Balcony) {
        guard !b.isPro || pro else {
            activeSheet = .paywall
            return
        }
        activeSheet = nil
        start(plan: DayPlan.make(seed: b.seed, hard: b.hard), balcony: b, run: .balcony(b.index))
    }

    func startPast(_ day: String) {
        guard pro else {
            activeSheet = .paywall
            return
        }
        activeSheet = nil
        start(plan: Days.plan(day), balcony: Balcony(index: Days.balcony(day)), run: .past(day))
    }

    func start(plan: DayPlan, balcony: Balcony, run: RunKind) {
        stopLoop()
        self.run = run
        self.balcony = balcony
        sim = Sim(plan: plan, relaxed: relaxed && pro)
        phase = .setup
        speed = 1
        selected = .tool(.fan)
        pops = []
        flewAt = [:]
        hitAt = [:]
        placedAt = [:]
        result = nil
        hintColumn = nil
        banner = save.tutorialDone ? nil : tr("雲が来る前に、右のはしに扇風機", "Put a fan on the right before clouds arrive")
        screen = .play
    }

    func quit() {
        press()
        stopLoop()
        screen = .home
        phase = .setup
    }

    // MARK: 置く

    func select(_ item: TrayItem) {
        press()
        selected = selected == item ? nil : item
    }

    /// 列をタップ：選んだ道具を置く。道具がある枠を、何も選ばずに押すと外す
    func tapColumn(_ c: Int) {
        guard phase != .done else { return }
        hintColumn = nil
        if let item = selected {
            if sim.apply(item, at: c) {
                placedAt[c] = sim.minute
                placeTick += 1
                play(item == .takeIn ? .tap : .clip)
                if item == .takeIn { pop(c, tr("部屋へ", "Inside"), good: true) }
                if banner != nil && phase == .setup { banner = nil }
            } else {
                badTick += 1
                play(.nope)
                banner = reason(item, c)
            }
        } else if sim.tools[c] != nil {
            sim.remove(at: c)
            press()
            pop(c, tr("外した", "Removed"), good: false)
        } else {
            press()
            banner = trf("%@：あと %d%% で乾く", "%@: %d%% to go", sim.plan.garments[c].name, Int((1 - sim.ratio(c)) * 100))
        }
    }

    private func reason(_ item: TrayItem, _ c: Int) -> String {
        switch item {
        case .tool:
            if sim.tools[c] != nil { return tr("その枠はふさがっている。道具を選ばずに押すと外せる", "That spot is taken. Deselect tools and tap to remove") }
        case .pin:
            if sim.pins[c] { return tr("もう洗濯ばさみが付いている", "Already pinned") }
        case .takeIn:
            if sim.takeInsLeft == 0 { return tr("取り込めるのは 1 日 1 枚だけ", "You can bring in only one item a day") }
        }
        if !sim.canAfford(item) { return trf("お日さまの光が %d 要る", "Needs %d sunlight", item.cost) }
        return tr("ここには置けない", "Can't place it here")
    }

    func showHint() {
        press()
        guard let h = Solver.hint(sim) else {
            banner = tr("いまは置かなくて大丈夫", "Nothing needed right now")
            return
        }
        let (item, c) = h
        selected = item
        hintColumn = c
        banner = trf("%@を %d 列目に", "%@ on column %d", item.name, c + 1)
    }

    // MARK: 進める

    func begin() {
        press()
        guard phase == .setup || phase == .paused else { return }
        if phase == .setup {
            bellTick += 1
            play(.chime)
            banner = tr("9:00 干した！ 5 時まで守ろう", "9:00 — hung out! Guard it till 5")
            save.tutorialDone = true
        }
        phase = .running
        if calm {
            // UI テスト：1 日を一気に進め、少し待って結果へ
            sim.runToEnd()
            banner = nil
            loop = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1200))
                self?.finish()
            }
            return
        }
        startLoop()
    }

    func pause() {
        press()
        guard phase == .running else { return }
        stopLoop()
        phase = .paused
    }

    func cycleSpeed() {
        press()
        speed = speed == 1 ? 2 : (speed == 2 ? 4 : 1)
    }

    private func startLoop() {
        stopLoop()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    private func stopLoop() {
        loop?.cancel()
        loop = nil
    }

    /// 0.1 秒ごと：×1 で 1 秒に 2 分（1 日 4 分）
    private func tick() {
        guard phase == .running else { return }
        carry += 0.2 * Double(speed)
        while carry >= 1 && !sim.finished {
            carry -= 1
            handle(sim.step())
        }
        pops.removeAll { sim.minute - $0.born > 24 }
        if sim.finished { finish() }
    }

    /// 撮影・デモ用：分を進める
    func advance(to minute: Int) {
        while sim.minute < minute && !sim.finished { handle(sim.step()) }
    }

    private func handle(_ events: [SimEvent]) {
        for e in events {
            switch e {
            case .dried(let c):
                dryTick += 1
                play(.dried)
                pop(c, tr("ふかふか！", "Fluffy!"), good: true)
            case .rainStarted(let c):
                hitAt[c] = sim.minute
                play(.rain)
                pop(c, tr("ぬれた", "Wet"), good: false)
            case .pooped(let c):
                hitAt[c] = sim.minute
                badTick += 1
                play(.splat)
                pop(c, tr("ふん！洗い直し", "Splat! Rewash"), good: false)
            case .scared(let c):
                play(.caw)
                pop(c, tr("追いはらった", "Shooed!"), good: true)
            case .flew(let c):
                flewAt[c] = sim.minute
            case .pollened(let c):
                pop(c, tr("花粉", "Pollen"), good: false)
            case .cloudGone, .gustPassed:
                break
            }
        }
        let flew = events.compactMap { e -> Int? in if case .flew(let c) = e { return c } else { return nil } }
        if let first = flew.first {
            badTick += 1
            play(.gust)
            pop(first, flew.count == 1 ? tr("飛んだ！", "Blown away!") : trf("%d 枚飛んだ！", "%d blown away!", flew.count), good: false)
            banner = tr("突風！ 洗濯ばさみのない軽い服が飛んだ", "Gust! Unpinned light clothes blew away")
        }
        let g = sim.plan.gust
        if g.strength >= 2 && sim.minute == g.time - Rules.gustWarning {
            banner = tr("突風注意！ 軽い服に洗濯ばさみ", "Gust coming! Pin light clothes")
            badTick += 1
        }
    }

    private func pop(_ c: Int, _ text: String, good: Bool) {
        pops.append(Pop(column: c, text: text, good: good, born: sim.minute))
        if pops.count > 6 { pops.removeFirst(pops.count - 6) }
    }

    func finish() {
        stopLoop()
        guard phase != .done else { return }
        phase = .done
        let stars = sim.stars
        var streak = save.streak, newBest = false, counts = false
        switch run {
        case .daily(let day):
            let rec = DayRecord(dried: sim.driedCount, total: sim.columns, stars: stars, score: sim.score, balcony: balcony.index)
            counts = !playedToday
            let r = save.recordDaily(day: day, yesterday: yesterday, record: rec)
            streak = r.streak
            newBest = r.newBest
        case .balcony(let i):
            save.recordBalcony(i, stars: stars)
        case .past:
            break
        }
        save.driedTotal += sim.driedCount
        save.playedTotal += 1
        if persists { save.store() }
        result = DayResult(dried: sim.driedCount, total: sim.columns, stars: stars, score: sim.score, flown: sim.flownCount,
                           pollen: sim.pollenCount, rewashed: sim.rewashCount, kind: run, streak: streak, newBest: newBest, counts: counts)
        doneTick += 1
        bellTick += 1
        play(stars == 3 ? .fanfare : .chime)
        banner = nil
        activeSheet = .result
    }

    /// 結果を閉じたとき：初めて星を取った日だけ Pro を見せる（同じ日に 2 回出さない）
    func resultClosed() {
        guard let r = result, r.stars >= 2, !pro, lastPaywallDay != today, !still, !calm else { return }
        lastPaywallDay = today
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            self.activeSheet = .paywall
        }
    }

    func retry() {
        press()
        activeSheet = nil
        start(plan: sim.plan, balcony: balcony, run: run)
    }

    // MARK: 手応え

    func press() { pressTick += 1; play(.tap) }

    func play(_ cue: SoundBox.Cue) {
        guard !still, !calm else { return }
        SoundBox.shared.play(cue, on: soundOn)
    }

    func warmUp() {}
}
