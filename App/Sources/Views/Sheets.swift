import StoreKit
import SwiftUI

struct SheetContent: View {
    let sheet: Sheet
    var body: some View {
        switch sheet {
        case .result: ResultSheet()
        case .balconies: BalconiesSheet()
        case .days: DaysSheet()
        case .settings: SettingsSheet()
        case .paywall: PaywallSheet()
        case .howto: HowtoSheet()
        }
    }
}

/// シートの共通の枠（夕方の空の地・上に見出しと閉じる）
private struct SheetFrame<Content: View>: View {
    @Environment(AppModel.self) private var model
    var title: String
    var closeID = "main.close"
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyBottom, Theme.tag], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text(title).font(Theme.title(22)).foregroundStyle(Theme.ink)
                Spacer()
                Button { model.press(); model.activeSheet = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .heavy)).frame(width: 20)
                }
                .buttonStyle(ChipButtonStyle())
                .accessibilityLabel(tr("閉じる", "Close"))
                .accessibilityIdentifier(closeID)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .background(Theme.skyBottom)
        }
    }
}

// MARK: 結果

struct ResultSheet: View {
    @Environment(AppModel.self) private var model
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let r = model.result {
            SheetFrame(title: tr("17:00 取り込み", "5:00 pm — bring it in")) {
                VStack(spacing: 12) {
                    Stars(count: r.stars, size: 40)
                        .scaleEffect(shown > 0 ? 1 : 0.6)
                        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.55), value: shown)
                    Text(headline(r)).font(Theme.title(26)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                    // 取り込んだ洗濯物（乾いたものが順にはねる）
                    LaundryBasket(sim: model.sim, shown: shown)
                        .frame(height: 96)
                    HStack(spacing: 8) {
                        number("\(r.dried)/\(r.total)", tr("ふかふか", "Dried"))
                        number("\(r.score)", tr("点", "Points"))
                        number(r.kind.countsForStreak ? "\(r.streak)" : "—", tr("日つづけて", "day streak"))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .tagCard()

                VStack(alignment: .leading, spacing: 8) {
                    line(r.flown == 0, r.flown == 0 ? tr("飛ばされた服はなかった", "Nothing blew away") : trf("突風で %d 枚飛んだ", "Gust took %d away", r.flown))
                    line(r.rewashed == 0, r.rewashed == 0 ? tr("鳥のふんはゼロ", "No bird mess") : trf("ふんで %d 枚洗い直し", "Rewashed after birds: %d", r.rewashed))
                    line(r.pollen <= 1, r.pollen == 0 ? tr("花粉なし", "Pollen-free") : (r.pollen == 1 ? tr("花粉が 1 枚に付いた", "Pollen on 1 item") : trf("花粉が %d 枚に付いた", "Pollen on %d items", r.pollen)))
                    Text(advice(r)).font(Theme.label(15, .semibold)).foregroundStyle(Theme.ink).padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .tagCard()

                if r.newBest && r.kind.countsForStreak {
                    Text(tr("連続の日数が、いちばん長くなった！", "Your longest streak yet!"))
                        .font(Theme.label(15, .heavy)).foregroundStyle(Theme.woodDeep)
                        .frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack(spacing: 10) {
                    Button { model.retry() } label: { Text(tr("同じ天気でもう一度", "Same weather again")).lineLimit(1).minimumScaleFactor(0.7) }
                        .buttonStyle(ChipButtonStyle())
                        .accessibilityIdentifier("main.retry")
                    Button { model.activeSheet = nil; model.quit() } label: { Text(tr("ホームへ", "Home")).lineLimit(1) }
                        .buttonStyle(SunButtonStyle())
                        .accessibilityIdentifier("main.home")
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Theme.tag)
            }
            .task {
                guard shown == 0 else { return }
                if model.still || reduceMotion { shown = 99; return }
                for i in 1...20 {
                    try? await Task.sleep(for: .milliseconds(i == 1 ? 150 : 55))
                    shown = i
                }
            }
        } else {
            SheetFrame(title: tr("結果", "Results")) {
                Text(tr("まだ結果がない。今日の洗濯を干してみよう", "No results yet. Try hanging today's laundry")).font(Theme.label(16)).foregroundStyle(Theme.ink)
            }
        }
    }

    private func number(_ v: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(Theme.digits(24)).foregroundStyle(Theme.ink)
            Text(label).font(Theme.label(12, .heavy)).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func headline(_ r: DayResult) -> String {
        switch r.stars {
        case 3: tr("ぜんぶ、ふかふか！", "Everything's fluffy!")
        case 2: tr("ほとんど乾いた", "Almost all dry")
        case 1: tr("半分は乾いた", "Half of it dried")
        default: tr("部屋干しの夜", "Indoor drying tonight")
        }
    }

    private func advice(_ r: DayResult) -> String {
        if r.flown > 0 { return tr("突風の予報が出たら、くつしたとシャツに洗濯ばさみ。", "When a gust is forecast, pin the socks and shirts.") }
        if r.rewashed > 0 { return tr("鳥は予報の列に来る。かかしはとなりの列まで守る。", "Birds go to the forecast column. A scarecrow covers its neighbors too.") }
        if r.dried < r.total { return tr("傘を置きすぎると日陰で乾かない。雲は右の扇風機で散らそう。", "Too many umbrellas means shade. Break clouds with a fan on the right.") }
        return tr("明日はちがう天気が来る。連続の日数をのばそう。", "Tomorrow brings new weather. Keep your streak going.")
    }

    private func line(_ ok: Bool, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? Theme.good : Theme.bad)
            Text(text).font(Theme.label(15, .heavy)).foregroundStyle(Theme.ink)
        }
    }
}

/// 取り込んだ洗濯物のかご
private struct LaundryBasket: View {
    var sim: Sim
    var shown: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<sim.columns, id: \.self) { c in
                let g = sim.plan.garments[c]
                let dry = sim.isDry(c)
                VStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(sim.flown[c] ? Color.clear : (dry ? Theme.garment(g) : Theme.garment(g).opacity(0.45)))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(sim.flown[c] ? Theme.bad : Theme.ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: sim.flown[c] ? [4, 3] : [])))
                        .frame(width: 30, height: 36)
                        .offset(y: dry && shown > c ? -8 : 0)
                        .animation(.spring(response: 0.3, dampingFraction: 0.45), value: shown)
                    Image(systemName: sim.flown[c] ? "wind" : (dry ? "checkmark" : "drop.fill"))
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(sim.flown[c] ? Theme.bad : (dry ? Theme.good : Theme.rain))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(g.name + (dry ? tr("：乾いた", ": dry") : (sim.flown[c] ? tr("：飛んだ", ": blown away") : tr("：生乾き", ": damp"))))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            // かご
            RoundedRectangle(cornerRadius: 18).fill(Theme.woodSoft)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.wood, lineWidth: 2))
        )
    }
}

// MARK: ベランダの一覧

struct BalconiesSheet: View {
    @Environment(AppModel.self) private var model
    private let cols = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    var body: some View {
        SheetFrame(title: tr("ベランダ", "Balconies")) {
            Text(tr("どのベランダも、決まった天気。星 3 つを目指そう。21 からはむずかしい天気（Pro）。",
                    "Each balcony has fixed weather. Aim for 3 stars. From 21 on, tougher weather (Pro)."))
                .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(Balcony.all) { b in
                    let locked = b.isPro && !model.pro
                    Button { model.press(); model.startBalcony(b) } label: {
                        VStack(spacing: 4) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12).fill(sceneryColor(b.scenery))
                                Text("\(b.index + 1)").font(Theme.digits(24)).foregroundStyle(.white)
                                    .shadow(color: Theme.ink.opacity(0.4), radius: 0, x: 0, y: 1)
                                if locked {
                                    Image(systemName: "lock.fill").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                                        .padding(5).background(Circle().fill(Theme.ink.opacity(0.6)))
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(5)
                                }
                            }
                            .frame(height: 58)
                            Text(b.name).font(Theme.label(11, .heavy)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                            Stars(count: model.save.balconyStars[b.index] ?? 0, size: 11)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.tag))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.tagLine, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(b.index == 0 ? "main.balcony0" : "balcony\(b.index)")
                }
            }
        }
    }

    private func sceneryColor(_ s: Scenery) -> Color {
        switch s {
        case .city: Color(hex: 0x5C8FC7)
        case .garden: Color(hex: 0x4FA466)
        case .rooftop: Color(hex: 0x7B8FA8)
        case .seaside: Color(hex: 0x2F8FD0)
        case .hills: Color(hex: 0x6AAE6E)
        }
    }
}

// MARK: 過去の日

struct DaysSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SheetFrame(title: tr("過去の日", "Past days")) {
            Text(model.pro ? tr("過去 30 日の天気を、もう一度干せる。", "Replay the weather of the last 30 days.")
                 : tr("遊んだ日の星。過去の天気のやり直しは Pro。", "Stars from days you played. Replaying past weather is Pro."))
                .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
            VStack(spacing: 8) {
                ForEach(1...30, id: \.self) { back in
                    let day = Days.offset(model.now, days: -back, calendar: model.calendar)
                    let rec = model.save.days[day]
                    Button { model.press(); model.startPast(day) } label: {
                        HStack(spacing: 10) {
                            Text(Days.short(day)).font(Theme.digits(16)).foregroundStyle(Theme.ink).frame(width: 54, alignment: .leading)
                            Text(Balcony(index: Days.balcony(day)).name).font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer()
                            if let rec {
                                Stars(count: rec.stars, size: 13)
                            } else {
                                Text(tr("未", "—")).font(Theme.label(13, .heavy)).foregroundStyle(Theme.inkSoft)
                            }
                            Image(systemName: model.pro ? "arrow.counterclockwise" : "lock.fill").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.woodDeep)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.tag))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.tagLine, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: 設定

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        SheetFrame(title: tr("設定", "Settings")) {
            group(tr("音と振動", "Sound & haptics")) {
                Toggle(tr("効果音", "Sound effects"), isOn: $model.soundOn)
                Toggle(tr("振動", "Haptics"), isOn: $model.hapticsOn)
            }
            group(tr("Pro", "Pro")) {
                Toggle(tr("のんびり（雨が弱い）", "Relaxed (lighter rain)"), isOn: $model.relaxed).disabled(!model.pro)
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("洗濯物の柄", "Laundry pattern")).font(Theme.label(15))
                    Picker(tr("洗濯物の柄", "Laundry pattern"), selection: $model.pattern) {
                        Text(tr("無地", "Plain")).tag(0)
                        Text(tr("しま", "Stripes")).tag(1)
                        Text(tr("チェック", "Check")).tag(2)
                        Text(tr("花", "Flowers")).tag(3)
                    }
                    .pickerStyle(.segmented)
                    .disabled(!model.pro)
                }
                if !model.pro {
                    Button { model.press(); model.activeSheet = .paywall } label: { Text(tr("Pro を見る", "See Pro")) }
                        .buttonStyle(SunButtonStyle())
                        .accessibilityIdentifier("settings.pro")
                }
                Button { Task { await model.purchases.restore(); model.syncPro() } } label: {
                    Text(tr("購入を復元", "Restore purchases")).font(Theme.label(15))
                }
            }
            group(tr("このアプリ", "About")) {
                Button { model.press(); model.activeSheet = .howto } label: { Text(tr("遊び方", "How to play")).font(Theme.label(15)) }
                Link(tr("プライバシーポリシー", "Privacy policy"), destination: URL(string: "https://github.com/enludus-daily/app-20261130-dry-by-five/blob/main/PRIVACY.md")!)
                    .font(Theme.label(15))
                Text(tr("データはこの端末の中だけ。集めない・送らない。", "Your data stays on this device. Nothing is collected or sent."))
                    .font(Theme.label(13, .semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .tint(Theme.sunDeep)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.title(17)).foregroundStyle(Theme.ink).padding(.leading, 16)
            content()
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tagCard()
    }
}

// MARK: 遊び方

struct HowtoSheet: View {
    var body: some View {
        SheetFrame(title: tr("遊び方", "How to play")) {
            ForEach(rows.indices, id: \.self) { i in
                let row = rows[i]
                HStack(alignment: .top, spacing: 12) {
                    TrayGlyph(item: row.0).frame(width: 34, height: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.0.name).font(Theme.label(16, .heavy)).foregroundStyle(Theme.ink)
                        Text(row.1).font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.leading, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .tagCard(padding: 14)
            }
            Text(tr("お日さまの光は 5 分ごとに 1、1 枚乾くたびに 3 たまる。道具を外すと半分戻る（道具を選ばずに枠を押す）。",
                    "Sunlight grows by 1 every 5 minutes and by 3 for each dried item. Removing a tool refunds half (tap its spot with nothing selected)."))
                .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
        }
    }

    private var rows: [(TrayItem, String)] {
        [(.tool(.umbrella), Tool.umbrella.role), (.tool(.scarecrow), Tool.scarecrow.role), (.tool(.fan), Tool.fan.role),
         (.pin, tr("突風で飛ばないように留める。くつした・シャツ・シーツは軽い", "Holds against gusts. Socks, shirts and sheets are light")),
         (.takeIn, tr("1 日 1 枚だけ部屋へ。安全だけど乾きは遅い", "Bring one item inside a day. Safe, but slow to dry"))]
    }
}

// MARK: Pro

struct PaywallSheet: View {
    @Environment(AppModel.self) private var model
    @State private var buying = false
    @State private var message: String?

    var body: some View {
        SheetFrame(title: tr("ほしもの日和 Pro", "Dry by Five Pro")) {
            Text(tr("一度の購入で、ずっと。毎日の天気は無料のまま。", "One purchase, forever. The daily weather stays free."))
                .font(Theme.label(15, .semibold)).foregroundStyle(Theme.ink)
            // 柄の見本（Pro の中身を先に見せる）
            BalconyCanvas(sim: Showcase.sim(0), balcony: Balcony(index: 23), pattern: 1)
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusM))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusM).stroke(.white, lineWidth: 3))
                .accessibilityHidden(true)
            perk("square.grid.3x3.fill", tr("ベランダ 50（21〜50 はむずかしい天気）", "50 balconies (21–50 bring tougher weather)"),
                 tr("雨雲と鳥が 1 つずつ多い。上手な置き方でも気が抜けない", "One more cloud and bird each. Even good plans get tested"))
            perk("calendar", tr("過去 30 日の天気をやり直す", "Replay the last 30 days"),
                 tr("連続が切れた日も、星 3 つを取りに行ける", "Go back for 3 stars on days you missed"))
            perk("cloud.sun.fill", tr("のんびりモード", "Relaxed mode"), tr("雨が 4 割弱い。寝る前にのんびり", "Rain is 40% lighter. Wind down before bed"))
            perk("tshirt.fill", tr("洗濯物の柄 3 種", "3 laundry patterns"), tr("しま・チェック・花", "Stripes, check, flowers"))

            if let product = model.purchases.products.first {
                Button {
                    buying = true
                    Task {
                        let outcome = await model.purchases.purchase(product)
                        model.syncPro()
                        buying = false
                        switch outcome {
                        case .purchased: model.activeSheet = nil
                        case .failed: message = tr("購入できませんでした。時間をおいて試してください。", "The purchase didn't go through. Please try again later.")
                        case .pending: message = tr("承認を待っています。", "Waiting for approval.")
                        case .cancelled: break
                        }
                    }
                } label: {
                    Text(trf("%@ で Pro にする", "Get Pro for %@", product.displayPrice))
                }
                .buttonStyle(SunButtonStyle())
                .disabled(buying || model.pro)
                .accessibilityIdentifier("paywall.buy")
            } else {
                Text(model.purchases.loadState == .loading ? tr("読み込み中…", "Loading…")
                     : tr("いまは購入できません。通信を確かめて、あとでもう一度開いてください。", "Purchases aren't available right now. Check your connection and try again later."))
                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.sunSoft))
            }
            if model.pro {
                Text(tr("Pro を使っています。ありがとう！", "You have Pro. Thank you!")).font(Theme.label(15, .heavy)).foregroundStyle(Theme.good)
            }
            if let message {
                Text(message).font(Theme.label(14, .semibold)).foregroundStyle(Theme.bad)
            }
            Button {
                Task { await model.purchases.restore(); model.syncPro() }
            } label: {
                Text(tr("購入を復元", "Restore purchases")).font(Theme.label(15))
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
        }
        .task { if model.purchases.products.isEmpty { await model.purchases.load(); model.syncPro() } }
    }

    private func perk(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.sunDeep).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.label(16, .heavy)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.label(14, .semibold)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.leading, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tagCard(padding: 14)
    }
}
