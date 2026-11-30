import SwiftUI

/// 遊ぶ画面：上に時計とお日さまの光、まん中にベランダ、下に天気予報・道具の列・はじめる/速さ/ヒント（画面の下に固定）
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if sizeClass == .regular {
                // 広い画面（Duo の内側）：左にベランダと はじめる、右に天気予報と道具（幅に合わせて右の幅を決める）
                GeometryReader { geo in
                    let panel = min(340, max(200, geo.size.width * 0.4))
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            TopBar()
                            BalconyStage()
                            Controls()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Theme.woodSoft.ignoresSafeArea(edges: .bottom))
                        }
                        VStack(spacing: 12) {
                            ForecastList()
                            Spacer(minLength: 0)
                            ToolTray(perRow: panel < 300 ? 3 : 5)
                        }
                        .padding(12)
                        .frame(width: panel)
                        .background(Theme.woodSoft.ignoresSafeArea(edges: .bottom))
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.wood).frame(width: 3) }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    TopBar()
                    BalconyStage()
                    ForecastStrip()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 10) {
                        ToolTray()
                        Controls()
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(Theme.woodSoft.ignoresSafeArea(edges: .bottom))
                    .overlay(alignment: .top) { Rectangle().fill(Theme.wood).frame(height: 3) }
                }
            }
        }
        .background(Theme.skyTop.ignoresSafeArea())
    }
}

private struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Button { model.quit() } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .heavy))
                    .frame(width: 22)
            }
            .buttonStyle(ChipButtonStyle())
            .accessibilityLabel(tr("やめる", "Quit"))
            .accessibilityIdentifier("main.quit")
            VStack(alignment: .leading, spacing: 0) {
                Text(model.balcony.name).font(Theme.label(13)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(Rules.clock(model.sim.minute)).font(Theme.digits(26)).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: Theme.radiusS).fill(Theme.tag))
            .layoutPriority(1)
            Spacer(minLength: 4)
            SunCount(value: model.sim.sun)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// ベランダの絵と、列のボタン・浮かぶ文字・知らせ
private struct BalconyStage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var animating: Bool {
        model.phase == .running && !model.still && !model.calm && !reduceMotion && model.activeSheet == nil
    }

    var body: some View {
        GeometryReader { geo in
            let st = Stage(size: geo.size, columns: model.sim.columns)
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !animating)) { tl in
                    BalconyCanvas(sim: model.sim, balcony: model.balcony, pattern: model.pro ? model.pattern : 0,
                                  time: animating ? tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) : 0,
                                  hint: model.hintColumn, flewAt: model.flewAt, hitAt: model.hitAt, placedAt: model.placedAt,
                                  evening: model.phase == .done ? 1 : nil)
                }
                .allowsHitTesting(false)
                ForEach(0..<model.sim.columns, id: \.self) { c in
                    let r = st.columnRect(c)
                    Button { model.tapColumn(c) } label: {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
                    .accessibilityLabel(columnLabel(c))
                    .accessibilityIdentifier("main.col\(c)")
                }
                ForEach(model.pops) { p in
                    let age = CGFloat(model.sim.minute - p.born)
                    Text(p.text)
                        .font(Theme.label(13, .heavy))
                        .foregroundStyle(p.good ? Theme.good : Theme.bad)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.tag))
                        .fixedSize()
                        .position(x: min(max(st.x(p.column), 50), st.w - 50), y: st.slotY - st.slotSize * 0.6 - age * 1.6 - CGFloat(p.column % 2) * 22)
                        .allowsHitTesting(false)
                }
                if let banner = model.banner {
                    Text(banner)
                        .font(Theme.label(15, .heavy))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Theme.tag))
                        .overlay(Capsule().stroke(Theme.sunDeep, lineWidth: 1.5))
                        .frame(maxWidth: geo.size.width - 24)
                        .position(x: geo.size.width / 2, y: st.h * 0.045 + 14)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
        .clipped()
    }

    private func columnLabel(_ c: Int) -> String {
        let g = model.sim.plan.garments[c]
        var s = trf("%d 列目：%@ 乾き %d%%", "Column %d: %@, %d%% dry", c + 1, g.name, Int(model.sim.ratio(c) * 100))
        if let t = model.sim.tools[c] { s += "・" + t.name }
        return s
    }
}

/// 天気予報（9:00〜17:00 の線に、雲・鳥・花粉・突風の印と、いまの時刻）
struct ForecastStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.tag).frame(height: 30)
                Capsule().fill(Theme.sunSoft)
                    .frame(width: max(30, w * CGFloat(model.sim.minute) / CGFloat(Rules.dayLength)), height: 30)
                ForEach(model.sim.plan.forecast) { f in
                    ForecastIcon(kind: f.kind, size: 18)
                        .position(x: 14 + (w - 28) * CGFloat(f.time) / CGFloat(Rules.dayLength), y: geo.size.height / 2)
                        .opacity(f.time + 25 < model.sim.minute ? 0.35 : 1)
                }
                Rectangle().fill(Theme.bad).frame(width: 2, height: 34)
                    .position(x: 14 + (w - 28) * CGFloat(model.sim.minute) / CGFloat(Rules.dayLength), y: geo.size.height / 2)
            }
        }
        .frame(height: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("天気予報", "Forecast"))
    }
}

/// 天気予報の一覧（広い画面）
struct ForecastList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("今日の天気予報", "Today's forecast")).font(Theme.title(18)).foregroundStyle(Theme.ink)
            ForEach(model.sim.plan.forecast.prefix(9)) { f in
                HStack(spacing: 10) {
                    Text(Rules.clock(f.time)).font(Theme.digits(15, .bold)).foregroundStyle(Theme.ink).frame(width: 52, alignment: .leading)
                    ForecastIcon(kind: f.kind, size: 20)
                    Text(ForecastIcon.describe(f.kind)).font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                }
                .opacity(f.time + 25 < model.sim.minute ? 0.4 : 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tagCard()
    }
}

struct ForecastIcon: View {
    var kind: Forecast.Kind
    var size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.8, weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
    }

    private var symbol: String {
        switch kind {
        case .cloud: "cloud.rain.fill"
        case .bird: "bird.fill"
        case .pollen: "aqi.medium"
        case .gust: "wind"
        }
    }

    private var color: Color {
        switch kind {
        case .cloud: Theme.rain
        case .bird: Color(hex: 0x3A4A5E)
        case .pollen: Theme.sunDeep
        case .gust(let s): s >= 2 ? Theme.bad : Theme.inkSoft
        }
    }

    static func describe(_ kind: Forecast.Kind) -> String {
        switch kind {
        case .cloud: tr("雨雲が右から", "Rain cloud from the right")
        case .bird(let c): trf("鳥が %d 列目へ", "Bird to column %d", c + 1)
        case .pollen(let c): trf("花粉 %d〜%d 列目", "Pollen, columns %d–%d", c + 1, c + 3)
        case .gust(let s): s >= 2 ? trf("突風 強さ %d", "Gust, strength %d", s) : tr("そよ風", "Breeze")
        }
    }
}

/// 道具の列（木の洗濯ばさみの形の札）
struct ToolTray: View {
    @Environment(AppModel.self) private var model
    var perRow = 5

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: perRow), spacing: 8) {
            ForEach(TrayItem.all, id: \.self) { item in
                let chosen = model.selected == item
                let afford = item == .takeIn ? model.sim.takeInsLeft > 0 : model.sim.canAfford(item)
                Button { model.select(item) } label: {
                    VStack(spacing: 2) {
                        TrayGlyph(item: item).frame(width: 30, height: 28)
                        Text(item.name).font(Theme.label(11, .heavy)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                        Text(item == .takeIn ? trf("あと %d", "%d left", model.sim.takeInsLeft) : "☀︎\(item.cost)")
                            .font(Theme.digits(11, .bold)).foregroundStyle(afford ? Theme.woodDeep : Theme.bad)
                    }
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(chosen ? Theme.sun : Theme.tag)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(chosen ? Theme.sunDeep : Theme.wood, lineWidth: chosen ? 2.5 : 1.2))
                    .offset(y: chosen ? -3 : 0)
                    .opacity(afford || chosen ? 1 : 0.6)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(item.name + "、" + (item == .takeIn ? "" : trf("光 %d", "%d sunlight", item.cost)))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("main.tray." + item.key)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: model.selected)
    }
}

/// 道具の小さい絵
struct TrayGlyph: View {
    var item: TrayItem
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            switch item {
            case .tool(.umbrella):
                var p = Path()
                p.move(to: CGPoint(x: 2, y: h * 0.5))
                p.addQuadCurve(to: CGPoint(x: w - 2, y: h * 0.5), control: CGPoint(x: w / 2, y: -h * 0.2))
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: 0xE5533D)))
                var s = Path()
                s.move(to: CGPoint(x: w / 2, y: h * 0.5)); s.addLine(to: CGPoint(x: w / 2, y: h * 0.9))
                s.addQuadCurve(to: CGPoint(x: w / 2 - 6, y: h * 0.9), control: CGPoint(x: w / 2 - 3, y: h))
                ctx.stroke(s, with: .color(Theme.woodDeep), lineWidth: 2)
            case .tool(.scarecrow):
                var s = Path()
                s.move(to: CGPoint(x: w / 2, y: h * 0.35)); s.addLine(to: CGPoint(x: w / 2, y: h))
                s.move(to: CGPoint(x: 4, y: h * 0.55)); s.addLine(to: CGPoint(x: w - 4, y: h * 0.55))
                ctx.stroke(s, with: .color(Theme.woodDeep), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: w / 2 - 6, y: h * 0.12, width: 12, height: 12)), with: .color(Theme.woodSoft))
                ctx.fill(Path(ellipseIn: CGRect(x: w / 2 - 10, y: h * 0.1, width: 20, height: 5)), with: .color(Theme.sun))
            case .tool(.fan):
                ctx.fill(Path(ellipseIn: CGRect(x: w / 2 - 12, y: 1, width: 24, height: 24)), with: .color(Color(hex: 0xDFF3FF)))
                for k in 0..<3 {
                    let a = Double(k) * 2 * .pi / 3
                    ctx.fill(Path(ellipseIn: CGRect(x: w / 2 + CGFloat(cos(a)) * 6 - 4, y: 13 + CGFloat(sin(a)) * 6 - 4, width: 8, height: 8)), with: .color(Color(hex: 0x4FB0E8)))
                }
                ctx.stroke(Path(ellipseIn: CGRect(x: w / 2 - 12, y: 1, width: 24, height: 24)), with: .color(Color(hex: 0x5D7A96)), lineWidth: 1.5)
            case .pin:
                for dx in [-5.0, 5.0] {
                    let r = CGRect(x: w / 2 + dx - 4, y: 2, width: 8, height: h - 4)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(Theme.wood))
                    ctx.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(Theme.woodDeep), lineWidth: 1.2)
                }
                ctx.fill(Path(CGRect(x: w / 2 - 9, y: h * 0.45, width: 18, height: 3)), with: .color(Color(hex: 0x9AAABB)))
            case .takeIn:
                var house = Path()
                house.move(to: CGPoint(x: w / 2, y: 2))
                house.addLine(to: CGPoint(x: w - 4, y: h * 0.42))
                house.addLine(to: CGPoint(x: w - 7, y: h * 0.42))
                house.addLine(to: CGPoint(x: w - 7, y: h - 2))
                house.addLine(to: CGPoint(x: 7, y: h - 2))
                house.addLine(to: CGPoint(x: 7, y: h * 0.42))
                house.addLine(to: CGPoint(x: 4, y: h * 0.42))
                house.closeSubpath()
                ctx.fill(house, with: .color(Theme.wood))
                ctx.fill(Path(roundedRect: CGRect(x: w / 2 - 4, y: h * 0.6, width: 8, height: h * 0.4 - 2), cornerRadius: 2), with: .color(Theme.woodDeep))
            }
        }
        .accessibilityHidden(true)
    }
}

/// はじめる・止める・速さ・ヒント
private struct Controls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Button { model.showHint() } label: {
                Label(tr("ヒント", "Hint"), systemImage: "lightbulb.fill").labelStyle(.iconOnly)
                    .frame(width: 24)
            }
            .buttonStyle(ChipButtonStyle())
            .accessibilityLabel(tr("ヒント", "Hint"))
            .accessibilityIdentifier("main.hint")
            .frame(width: 60)

            Button {
                if model.phase == .running { model.pause() } else if model.phase == .done { model.activeSheet = .result } else { model.begin() }
            } label: {
                Text(mainTitle).lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(SunButtonStyle())
            .accessibilityIdentifier("main.start")
            .frame(maxWidth: .infinity)

            Button { model.cycleSpeed() } label: {
                Text("×\(model.speed)").font(Theme.digits(16)).frame(width: 30)
            }
            .buttonStyle(ChipButtonStyle())
            .accessibilityLabel(trf("速さ %d 倍", "Speed %dx", model.speed))
            .accessibilityIdentifier("main.speed")
            .frame(width: 70)
        }
    }

    private var mainTitle: String {
        switch model.phase {
        case .setup: tr("干す！ 9:00 スタート", "Hang out! Start 9:00")
        case .running: tr("ひと休み", "Pause")
        case .paused: tr("つづける", "Resume")
        case .done: tr("結果を見る", "See results")
        }
    }
}
