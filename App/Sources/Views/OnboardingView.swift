import SwiftUI

/// はじめての案内（3 ページ）。絵はどれも本物のベランダの絵を、決まった場面で止めたもの
struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let page = model.onboardingPage
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.skyBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule().fill(i == page ? Theme.sun : Color.white.opacity(0.6)).frame(width: i == page ? 26 : 10, height: 10)
                    }
                }
                .padding(.top, 8)
                BalconyCanvas(sim: Showcase.sim(page), balcony: Balcony(index: [0, 2, 3][page]))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusL))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusL).stroke(.white, lineWidth: 3))
                    .frame(maxHeight: 360)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(title(page)).font(Theme.title(24)).foregroundStyle(Theme.ink)
                    Text(detail(page)).font(Theme.label(16, .semibold)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .tagCard(padding: 18)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if page < 2 {
                    Button { model.press(); model.onboardingPage += 1 } label: { Text(tr("つぎへ", "Next")) }
                        .accessibilityIdentifier("main.onboardNext")
                } else {
                    Button { model.press(); model.onboarded = true } label: { Text(tr("さっそく干す", "Let's hang it out")) }
                        .accessibilityIdentifier("main.onboardStart")
                }
            }
            .buttonStyle(SunButtonStyle())
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .animation(.easeOut(duration: 0.25), value: page)
    }

    private func title(_ p: Int) -> String {
        switch p {
        case 0: tr("9 時に干して、5 時まで守る", "Hang at 9. Guard it till 5.")
        case 1: tr("上の枠に、道具を置く", "Place tools in the spots above")
        default: tr("傘は守るけど、乾かない", "Umbrellas protect, but slow drying")
        }
    }

    private func detail(_ p: Int) -> String {
        switch p {
        case 0: tr("晴れのベランダに、雨雲・鳥・花粉・突風がやってくる。夕方 5 時に、ふかふかに乾いた枚数で星が付く。",
                   "Rain clouds, birds, pollen and gusts drift over a sunny balcony. At 5 pm, you earn stars for every fluffy, dry item.")
        case 1: tr("扇風機は雲を散らし、かかしは鳥を追い、洗濯ばさみは突風から守る。道具はお日さまの光で買う。",
                   "Fans break up clouds, scarecrows chase birds, clothespins hold against gusts. Pay with sunlight.")
        default: tr("傘の下は日陰になって、乾きが遅い。天気予報を見て、置く場所と時刻を考えよう。毎日ちがう天気が来る。",
                    "Under an umbrella it's shady and slow. Read the forecast and time your moves. The weather changes every day.")
        }
    }
}

/// 案内・撮影の決まった場面
enum Showcase {
    static func sim(_ page: Int) -> Sim {
        let garments: [Garment] = [.shirt, .towel, .socks, .sheet, .pants, .shirt, .towel]
        var plan = DayPlan(seed: 3, garments: garments, shade: Array(repeating: nil, count: garments.count), clouds: [], birds: [], pollen: [],
                           gust: GustPlan(time: 400, strength: 0))
        switch page {
        case 0:
            var sim = Sim(plan: plan)
            for _ in 0..<170 { sim.step() }
            return sim
        case 1:
            plan.clouds = [CloudPlan(start: 150, speed: 0.045, water: 110)]
            plan.birds = [BirdPlan(start: 160, column: 2)]
            var sim = Sim(plan: plan, sun: 60)
            sim.apply(.tool(.fan), at: 6)
            sim.apply(.tool(.scarecrow), at: 2)
            sim.apply(.pin, at: 0)
            sim.apply(.pin, at: 2)
            for _ in 0..<172 { sim.step() }
            return sim
        default:
            plan.clouds = [CloudPlan(start: 100, speed: 0.06, water: 300)]
            var sim = Sim(plan: plan, sun: 60)
            sim.apply(.tool(.umbrella), at: 4)
            sim.apply(.tool(.umbrella), at: 5)
            for _ in 0..<150 { sim.step() }
            return sim
        }
    }
}
