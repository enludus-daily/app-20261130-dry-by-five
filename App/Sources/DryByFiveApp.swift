import SwiftUI
import UIKit

@main
struct DryByFiveApp: App {
    /// アプリ全体で 1 つだけ
    private let model = Launch.shared

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}

struct RootView: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        ZStack {
            if !model.onboarded {
                OnboardingView().transition(.opacity)
            } else if model.screen == .play {
                PlayView().transition(.opacity)
            } else {
                HomeView().transition(.opacity)
            }
        }
        .animation(Launch.isFreshUITest ? nil : .easeOut(duration: 0.25), value: model.screen)
        .transaction { t in
            if Launch.isFreshUITest {
                t.disablesAnimations = true
                t.animation = nil
            }
        }
        .environment(model)
        // 晴れのベランダの色を自前で描くので、ライトに固定する
        .preferredColorScheme(.light)
        .sheet(item: $model.activeSheet, onDismiss: {
            if model.result != nil { model.resultClosed() }
        }) { sheet in
            SheetContent(sheet: sheet)
                .environment(model)
                .environment(\.locale, Lang.locale)
                .presentationCornerRadius(Theme.radiusL)
                .presentationDetents([.large])
        }
        // 手応えの表（README）：押す・置く・乾いた・雨/ふん/飛んだ・夕方・チャイム
        .sensoryFeedback(trigger: model.pressTick) { _, _ in model.hapticsOn ? .selection : nil }
        .sensoryFeedback(trigger: model.placeTick) { _, _ in model.hapticsOn ? .impact(weight: .light, intensity: 0.6) : nil }
        .sensoryFeedback(trigger: model.dryTick) { _, _ in model.hapticsOn ? .impact(weight: .medium) : nil }
        .sensoryFeedback(trigger: model.badTick) { _, _ in model.hapticsOn ? .error : nil }
        .sensoryFeedback(trigger: model.doneTick) { _, _ in model.hapticsOn ? .success : nil }
        .sensoryFeedback(trigger: model.bellTick) { _, _ in model.hapticsOn ? .impact(weight: .heavy, intensity: 0.6) : nil }
        .modifier(WideOverride(on: Launch.scene == "wide" || Launch.scene == "widehome"))
        .task { await Launch.run(model) }
        .task { await model.purchases.load(); model.syncPro() }
        .onAppear { model.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, v in model.reduceMotion = v }
        .onChange(of: scenePhase) { _, phase in
            guard !model.still, !Launch.isDemo, !Launch.isFreshUITest else { return }
            if phase == .active {
                model.now = Date()
                model.save.refreshStreak(today: model.today, yesterday: model.yesterday)
            } else if phase == .background, model.phase == .running {
                model.pause()
            }
        }
        .environment(\.locale, Lang.locale)
    }
}

/// 撮影の場面 wide だけ、広い画面の並べ方（size class regular）を強制する（Duo の内側は CI で描かれないため）
struct WideOverride: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            // CI の Duo は外側の画面（幅 466pt）しか撮れないので、内側に近い幅 820pt で並べて縮めて撮る
            GeometryReader { geo in
                let target: CGFloat = 820
                let scale = geo.size.width / target
                content
                    .environment(\.horizontalSizeClass, .regular)
                    .frame(width: target, height: geo.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
            }
        } else {
            content
        }
    }
}

/// 起動の仕方：ふつう・撮影（-screenshotScene <名前>）・デモ（-demo）・UI テスト（-uiTestFresh）。
/// 撮影とデモは見本のデータで動かし、保存されたデータを書き換えない
@MainActor
enum Launch {
    /// 撮る画面の名前。後ろに _ja を付けると日本語で撮る（CI のシミュレータは英語のため）
    static var scene: String? {
        var value = UserDefaults.standard.string(forKey: "screenshotScene") ?? ""
        if value.hasSuffix("_ja") { value = String(value.dropLast(3)) }
        return value.isEmpty || value == "launch" ? nil : value
    }

    static var forcesJapanese: Bool {
        UserDefaults.standard.string(forKey: "screenshotScene")?.hasSuffix("_ja") ?? false
    }

    static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    static var isFreshUITest: Bool { ProcessInfo.processInfo.arguments.contains("-uiTestFresh") }

    static let shared: AppModel = makeModel()

    /// 撮影の日（決まった日にして、今日の天気が毎回同じになるように）
    static func stageDate() -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 13, minute: 0)) ?? Date()
    }

    static func makeModel() -> AppModel {
        Lang.forcedJapanese = forcesJapanese
        if isFreshUITest {
            // シートの出入りの動きを止める（閉じかけのシートの下で、主なボタンが「押せない」と判定されないように）
            UIView.setAnimationsEnabled(false)
            let model = AppModel(persists: false, now: stageDate())
            model.soundOn = false
            model.calm = true
            return model
        }
        guard isDemo || scene != nil else { return AppModel() }
        let model = AppModel(persists: false, now: stageDate())
        model.still = scene != nil
        let name = scene ?? ""
        model.onboarded = !name.hasPrefix("onboarding")
        model.onboardingPage = name == "onboarding2" ? 1 : (name == "onboarding3" ? 2 : 0)
        if name != "empty" && !name.hasPrefix("onboarding") {
            model.save = sampleSave(model)
        }
        if isDemo { model.save.tutorialDone = true }
        return model
    }

    /// 見本：遊んで 6 日目くらい
    static func sampleSave(_ model: AppModel) -> SaveData {
        var s = SaveData()
        s.balconyStars = [0: 3, 1: 2, 2: 3, 3: 1, 4: 2, 6: 3, 7: 2, 9: 1, 12: 3]
        s.streak = 5
        s.bestStreak = 7
        s.lastDaily = model.yesterday
        s.tutorialDone = true
        s.driedTotal = 168
        s.playedTotal = 24
        for (i, st) in [3, 2, 0, 3, 2, 3].enumerated() where st > 0 {
            let day = Days.offset(model.now, days: -(6 - i), calendar: model.calendar)
            let total = 7
            let dried = st == 3 ? 7 : (st == 2 ? 6 : 4)
            s.days[day] = DayRecord(dried: dried, total: total, stars: st, score: dried * 120 + 40, balcony: Days.balcony(day))
        }
        return s
    }

    /// 天気予報に、強い突風（strength ≥ 2）と鳥がある無料のベランダ
    static func gustyBalcony() -> Balcony {
        let free = Array(Balcony.all.prefix(Balcony.freeCount))
        if let b = free.first(where: { DayPlan.make(seed: $0.seed).gust.strength >= 3 }) { return b }
        return free.first(where: { DayPlan.make(seed: $0.seed).gust.strength >= 2 }) ?? Balcony(index: 0)
    }

    static func run(_ model: AppModel) async {
        if isDemo {
            await Demo.play(model)
            return
        }
        guard let scene else { return }
        if scene.hasPrefix("onboarding") { return }
        switch scene {
        case "play", "wide":
            model.start(plan: model.todayPlan, balcony: model.todayBalcony, run: .daily(model.today))
            model.stage(to: 165, policy: Solver.good())
            model.phase = .running
            model.selected = .tool(.scarecrow)
        case "setup":
            model.start(plan: model.todayPlan, balcony: model.todayBalcony, run: .daily(model.today))
            model.showHint()
        case "rain":
            // 何も置かずに雨雲が来て、ぬれている
            model.start(plan: model.todayPlan, balcony: model.todayBalcony, run: .daily(model.today))
            let first = model.sim.plan.clouds.first?.start ?? 60
            model.stage(to: first + 75, policy: { _ in [] })
            model.phase = .paused
            model.banner = tr("雨！ 傘か扇風機を", "Rain! Umbrella or fan, quick")
        case "gust":
            let b = gustyBalcony()
            let plan = DayPlan.make(seed: b.seed, hard: b.hard)
            model.start(plan: plan, balcony: b, run: .balcony(b.index))
            model.stage(to: plan.gust.time + 5, policy: Solver.good(pins: false))
            model.phase = .running
        case "evening":
            model.start(plan: model.todayPlan, balcony: model.todayBalcony, run: .daily(model.today))
            model.stage(to: 455, policy: Solver.good())
            model.phase = .running
        case "result":
            model.start(plan: model.todayPlan, balcony: model.todayBalcony, run: .daily(model.today))
            model.stage(to: Rules.dayLength, policy: Solver.good())
            model.finish()
        case "pro":
            model.forcePro = true
            model.pattern = 2
            let b = Balcony(index: 23)
            model.start(plan: DayPlan.make(seed: b.seed, hard: true), balcony: b, run: .balcony(b.index))
            model.stage(to: 240, policy: Solver.good())
            model.phase = .running
        case "balconies": model.activeSheet = .balconies
        case "days": model.activeSheet = .days
        case "settings": model.activeSheet = .settings
        case "paywall": model.activeSheet = .paywall
        case "howto": model.activeSheet = .howto
        default: break
        }
    }
}

extension AppModel {
    /// 撮影・デモ：決まった置き方で、決まった分まで進める
    func stage(to minute: Int, policy: (Sim) -> [(TrayItem, Int)]) {
        while sim.minute < minute && !sim.finished {
            for (item, c) in policy(sim) {
                if sim.apply(item, at: c) { placedAt[c] = sim.minute }
            }
            advance(to: sim.minute + 1)
        }
        pops.removeAll { sim.minute - $0.born > 18 }
        banner = nil
    }

    /// デモ：解き手の置き方を、置いたときの手応えつきで
    func autoPlace(_ item: TrayItem, _ c: Int) {
        guard sim.apply(item, at: c) else { return }
        placedAt[c] = sim.minute
        placeTick += 1
        play(.clip)
    }
}

/// デモの再生（YouTube の録画用。人の操作なしで約 20 秒）
/// 今日のベランダ → 右に扇風機・鳥の列にかかし → 干す → 早回しで雨雲が散り鳥が逃げる → 夕方 → 結果
@MainActor
enum Demo {
    static func play(_ model: AppModel) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .milliseconds(Int(s * 1000))) }
        model.soundOn = true
        model.onboarded = true
        await wait(1.6)
        model.startDaily()
        await wait(1.0)
        let n = model.sim.columns
        model.selected = .tool(.fan)
        model.press()
        await wait(0.4)
        model.tapColumn(n - 1)
        await wait(0.6)
        if let b = model.sim.plan.birds.first {
            model.selected = .tool(.scarecrow)
            model.press()
            await wait(0.4)
            model.tapColumn(b.column)
            await wait(0.5)
        }
        model.begin()
        model.speed = 14
        while model.phase == .running {
            for (item, c) in Solver.good()(model.sim) { model.autoPlace(item, c) }
            await wait(0.1)
        }
    }
}
