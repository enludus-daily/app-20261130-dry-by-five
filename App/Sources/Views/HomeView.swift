import SwiftUI

/// ホーム：今日のベランダと天気予報、連続日数と星。「干す」は画面の下に固定
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.skyBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if sizeClass == .regular {
                GeometryReader { geo in
                    let side = min(360, max(230, geo.size.width * 0.5))
                    VStack(spacing: 14) {
                        Header()
                        HStack(alignment: .top, spacing: 14) {
                            Hero().frame(maxHeight: .infinity)
                            ScrollView {
                                VStack(spacing: 14) {
                                    TodayCard()
                                    StatsCard()
                                }
                            }
                            .frame(width: side)
                        }
                    }
                    .padding(16)
                }
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        Header()
                        Hero().frame(height: 250)
                        TodayCard()
                        StatsCard()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Shortcuts()
                Button { model.startDaily() } label: {
                    Text(model.playedToday ? tr("もう一度干す（よいほうを残す）", "Hang it again (best counts)") : tr("今日の洗濯を干す", "Hang today's laundry"))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .buttonStyle(SunButtonStyle())
                .accessibilityIdentifier("main.daily")
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Theme.woodSoft.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Rectangle().fill(Theme.wood).frame(height: 3) }
        }
    }
}

private struct Header: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("ほしもの日和", "Dry by Five")).font(Theme.title(30)).foregroundStyle(.white)
                    .shadow(color: Theme.ink.opacity(0.35), radius: 0, x: 0, y: 2)
                Text(model.now, format: .dateTime.month().day().weekday(.wide))
                    .font(Theme.label(15, .heavy)).foregroundStyle(.white)
                    .shadow(color: Theme.ink.opacity(0.35), radius: 0, x: 0, y: 1)
            }
            Spacer()
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    SunIcon().frame(width: 22, height: 22)
                    Text("\(model.save.streak)").font(Theme.digits(24)).foregroundStyle(Theme.ink)
                }
                Text(tr("日つづけて", "day streak")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.inkSoft)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Theme.radiusM).fill(Theme.tag))
            .accessibilityElement(children: .combine)
        }
    }
}

/// 今日のベランダの絵（9:00 の干したて）
private struct Hero: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sim = Sim(plan: model.todayPlan)
        BalconyCanvas(sim: sim, balcony: model.todayBalcony, pattern: model.pro ? model.pattern : 0)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusL))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusL).stroke(.white, lineWidth: 3))
            .overlay(alignment: .topLeading) {
                Text(trf("今日のベランダ：%@", "Today: %@", model.todayBalcony.name))
                    .font(Theme.label(13, .heavy)).foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Theme.tag))
                    .padding(12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trf("今日のベランダ：%@。洗濯物 %d 枚", "Today's balcony: %@. %d items", model.todayBalcony.name, sim.columns))
    }
}

/// 今日の天気予報（数）と、遊んだあとの結果
private struct TodayCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let plan = model.todayPlan
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("今日の天気予報", "Today's forecast")).font(Theme.title(18)).foregroundStyle(Theme.ink)
                Spacer()
                Text(trf("洗濯物 %d 枚", "%d items", plan.columns)).font(Theme.label(13, .heavy)).foregroundStyle(Theme.inkSoft)
            }
            .padding(.leading, 16)
            HStack(spacing: 8) {
                chip(.cloud, trf("雨雲 ×%d", "Rain ×%d", plan.clouds.count))
                chip(.bird(0), trf("鳥 ×%d", "Birds ×%d", plan.birds.count))
                chip(.pollen(0), trf("花粉 ×%d", "Pollen ×%d", plan.pollen.count))
                chip(.gust(plan.gust.strength), plan.gust.strength >= 2 ? trf("突風 %d", "Gust %d", plan.gust.strength) : tr("そよ風", "Breeze"))
            }
            if let rec = model.save.days[model.today] {
                HStack(spacing: 10) {
                    Stars(count: rec.stars, size: 18)
                    Text(trf("%d / %d 枚 ふかふか", "%d / %d dried", rec.dried, rec.total)).font(Theme.label(15, .heavy)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(trf("%d 点", "%d pts", rec.score)).font(Theme.digits(15)).foregroundStyle(Theme.woodDeep)
                }
            } else {
                Text(tr("雲は右から来る。来る前に右のはしへ扇風機を置こう", "Clouds come from the right. Put a fan there first"))
                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tagCard()
    }

    private func chip(_ kind: Forecast.Kind, _ text: String) -> some View {
        VStack(spacing: 3) {
            ForecastIcon(kind: kind, size: 24)
            Text(text).font(Theme.label(12, .heavy)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.skyBottom.opacity(0.45)))
    }
}

private struct StatsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.save
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("これまで", "So far")).font(Theme.title(18)).foregroundStyle(Theme.ink).padding(.leading, 16)
            if s.playedTotal == 0 {
                Text(tr("まだ記録がない。今日の洗濯を干して、ベランダの星を集めよう", "No records yet. Hang today's laundry and start collecting stars"))
                    .font(Theme.label(14, .semibold)).foregroundStyle(Theme.ink)
            } else {
                HStack(spacing: 8) {
                    stat("\(s.totalStars)", tr("星", "Stars"))
                    stat("\(s.driedTotal)", tr("乾かした", "Dried"))
                    stat("\(s.bestStreak)", tr("最長の連続", "Best streak"))
                }
            }
            WeekRow()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tagCard()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.digits(24)).foregroundStyle(Theme.ink)
            Text(label).font(Theme.label(12, .heavy)).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }
}

/// この 7 日の星
private struct WeekRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            ForEach((0..<7).reversed(), id: \.self) { back in
                let day = Days.offset(model.now, days: -back, calendar: model.calendar)
                let rec = model.save.days[day]
                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(rec == nil ? Theme.tagLine.opacity(0.5) : Theme.sunSoft)
                        if let rec {
                            Text("\(rec.stars)").font(Theme.digits(14)).foregroundStyle(Theme.woodDeep)
                        }
                        if back == 0 { Circle().stroke(Theme.sunDeep, lineWidth: 2) }
                    }
                    .frame(width: 30, height: 30)
                    Text(Days.short(day)).font(Theme.digits(10, .bold)).foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct Shortcuts: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Button { model.press(); model.activeSheet = .balconies } label: {
                Label(tr("ベランダ", "Balconies"), systemImage: "square.grid.2x2.fill").lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityIdentifier("main.balconies")
            Button { model.press(); model.activeSheet = .days } label: {
                Label(tr("過去の日", "Past days"), systemImage: "calendar").lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityIdentifier("main.days")
            Button { model.press(); model.activeSheet = .settings } label: {
                Label(tr("設定", "Settings"), systemImage: "gearshape.fill").lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityIdentifier("main.settings")
        }
        .buttonStyle(ChipButtonStyle())
    }
}
