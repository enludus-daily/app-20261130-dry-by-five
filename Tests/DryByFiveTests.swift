import Foundation
import Testing
@testable import DryByFive

/// うれしい・惜しい・怖いを数字で確かめる（README「うれしい・怖いを数字で」。試作の Python と同じ種 0〜199）
struct BalanceTests {
    let seeds = (0..<200).map { UInt64($0) }

    func driedShare(_ policy: (Sim) -> [(TrayItem, Int)]) -> (dried: Double, flewDays: Double) {
        var dried = 0, total = 0, flew = 0
        for s in seeds {
            var sim = Sim(plan: DayPlan.make(seed: s))
            sim.runToEnd(policy)
            dried += sim.driedCount
            total += sim.columns
            if sim.flownCount > 0 { flew += 1 }
        }
        return (Double(dried) / Double(total), Double(flew) / Double(seeds.count))
    }

    @Test func goodPlayDriesNearlyEverything() {
        let r = driedShare(Solver.good())
        #expect(r.dried >= 0.9, "上手な置き方で 9 割以上乾く: \(r.dried)")
        #expect(r.flewDays == 0)
    }

    @Test func doingNothingDriesAboutAThird() {
        let r = driedShare { _ in [] }
        #expect(r.dried >= 0.3 && r.dried <= 0.4, "何も置かないと 3〜4 割: \(r.dried)")
    }

    @Test func umbrellasEverywhereLeaveSomeDamp() {
        var damp = 0, total = 0
        for s in seeds {
            var plan = DayPlan.make(seed: s)
            plan.birds = []
            plan.gust.strength = 0
            var sim = Sim(plan: plan, sun: 200)
            sim.runToEnd(Solver.umbrellas)
            damp += sim.columns - sim.driedCount
            total += sim.columns
        }
        let share = Double(damp) / Double(total)
        #expect(share >= 0.2 && share <= 0.4, "傘だらけだと 2〜4 割が乾かない: \(share)")
    }

    @Test func skippingClothespinsLosesLaundrySomeDays() {
        let r = driedShare(Solver.good(pins: false))
        #expect(r.flewDays >= 0.2 && r.flewDays <= 0.4, "洗濯ばさみなしで飛ぶ日が 2〜4 割: \(r.flewDays)")
    }

    @Test func hardBalconiesAreHarderButFair() {
        var dried = 0, total = 0, easyDried = 0
        for b in Balcony.all.filter(\.hard) {
            var hard = Sim(plan: DayPlan.make(seed: b.seed, hard: true))
            hard.runToEnd(Solver.good())
            dried += hard.driedCount
            total += hard.columns
            var easy = Sim(plan: DayPlan.make(seed: b.seed, hard: true))
            easy.runToEnd { _ in [] }
            easyDried += easy.driedCount
        }
        #expect(Double(dried) / Double(total) >= 0.85)
        #expect(Double(easyDried) / Double(total) <= 0.4)
    }
}

struct RuleTests {
    func plan(_ garments: [Garment] = [.shirt, .towel, .socks, .sheet, .pants, .shirt]) -> DayPlan {
        DayPlan(seed: 1, garments: garments, shade: Array(repeating: nil, count: garments.count), clouds: [], birds: [], pollen: [],
                gust: GustPlan(time: 200, strength: 0))
    }

    @Test func sunnyDayDriesEverything() {
        var sim = Sim(plan: plan())
        sim.runToEnd()
        #expect(sim.driedCount == sim.columns)
        #expect(sim.stars == 3)
    }

    @Test func umbrellaBlocksRainButSlowsDrying() {
        var p = plan()
        p.clouds = [CloudPlan(start: 0, speed: 0.045, water: 200)]
        var open = Sim(plan: p)
        var covered = Sim(plan: p)
        covered.apply(.tool(.umbrella), at: 5)
        for _ in 0..<30 { open.step(); covered.step() }
        #expect(open.wetNow[5])
        #expect(!covered.wetNow[5])
        // 晴れの日の傘は遅い
        var a = Sim(plan: plan()), b = Sim(plan: plan())
        b.apply(.tool(.umbrella), at: 0)
        for _ in 0..<60 { a.step(); b.step() }
        #expect(b.progress[0] < a.progress[0])
    }

    @Test func scarecrowGuardsNeighbours() {
        var p = plan()
        p.birds = [BirdPlan(start: 10, column: 2)]
        var sim = Sim(plan: p)
        sim.apply(.tool(.scarecrow), at: 3)
        var events: [SimEvent] = []
        for _ in 0..<40 { events += sim.step() }
        #expect(events.contains(.scared(2)))
        #expect(sim.rewashed[2] == 0)
        var bare = Sim(plan: p)
        var e2: [SimEvent] = []
        for _ in 0..<40 { e2 += bare.step() }
        #expect(e2.contains(.pooped(2)))
        #expect(bare.rewashed[2] == 1)
    }

    @Test func clothespinHoldsAgainstGust() {
        var p = plan()
        p.gust = GustPlan(time: 5, strength: 3)
        var sim = Sim(plan: p)
        sim.apply(.pin, at: 0)
        for _ in 0..<10 { sim.step() }
        #expect(!sim.flown[0])        // シャツ：洗濯ばさみ
        #expect(sim.flown[2])         // くつした：飛ぶ
        #expect(!sim.flown[1])        // タオルは重い
    }

    @Test func fanBreaksCloudsAndBlowsPollen() {
        var p = plan()
        p.clouds = [CloudPlan(start: 0, speed: 0.045, water: 80)]
        p.pollen = [PollenPlan(start: 0, first: 3)]
        var sim = Sim(plan: p)
        sim.sun = 40
        sim.apply(.tool(.fan), at: 5)
        var events: [SimEvent] = []
        for _ in 0..<60 { events += sim.step() }
        #expect(events.contains(.cloudGone))
        #expect(!sim.pollened[4] && !sim.pollened[5])
        #expect(sim.pollened[3])
    }

    @Test func costsAndRefunds() {
        var sim = Sim(plan: plan())
        #expect(sim.sun == Rules.startSun)
        let placed = sim.apply(.tool(.fan), at: 0)
        #expect(placed)
        let second = sim.apply(.tool(.fan), at: 1)
        #expect(!second, "光が足りない")
        let taken = sim.apply(.tool(.umbrella), at: 0)
        #expect(!taken, "枠はふさがっている")
        sim.remove(at: 0)
        #expect(sim.sun == Rules.startSun - 10 + 5)
        let inside = sim.apply(.takeIn, at: 1)
        #expect(inside)
        let again = sim.apply(.takeIn, at: 2)
        #expect(!again, "取り込みは 1 日 1 回")
    }

    @Test func sameDateSameWeather() {
        #expect(Days.plan("2026-11-30") == Days.plan("2026-11-30"))
        #expect(Days.plan("2026-11-30") != Days.plan("2026-12-01"))
        #expect((0..<Balcony.freeCount).contains(Days.balcony("2026-11-30")))
    }

    @Test func hintSuggestsSomethingOnBusyDays() {
        var p = plan()
        p.clouds = [CloudPlan(start: 30, speed: 0.045, water: 80)]
        let sim = Sim(plan: p)
        let h = Solver.hint(sim)
        #expect(h?.0 == .tool(.fan))
        #expect(h?.1 == 5)
    }
}

struct SaveTests {
    let rec = DayRecord(dried: 6, total: 7, stars: 2, score: 700, balcony: 3)

    @Test func streakCountsConsecutiveDays() {
        var s = SaveData()
        #expect(s.recordDaily(day: "2026-11-29", yesterday: "2026-11-28", record: rec).streak == 1)
        #expect(s.recordDaily(day: "2026-11-30", yesterday: "2026-11-29", record: rec).streak == 2)
        // 同じ日の 2 回目は数えない
        #expect(s.recordDaily(day: "2026-11-30", yesterday: "2026-11-29", record: rec).streak == 2)
        #expect(s.recordDaily(day: "2026-12-02", yesterday: "2026-12-01", record: rec).streak == 1)
        #expect(s.bestStreak == 2)
    }

    @Test func keepsTheBetterRun() {
        var s = SaveData()
        _ = s.recordDaily(day: "2026-11-30", yesterday: "2026-11-29", record: rec)
        var worse = rec
        worse.score = 100
        _ = s.recordDaily(day: "2026-11-30", yesterday: "2026-11-29", record: worse)
        #expect(s.days["2026-11-30"]?.score == 700)
    }

    @Test func streakResetsAfterAMissedDay() {
        var s = SaveData()
        _ = s.recordDaily(day: "2026-11-28", yesterday: "2026-11-27", record: rec)
        s.refreshStreak(today: "2026-11-30", yesterday: "2026-11-29")
        #expect(s.streak == 0)
    }
}
