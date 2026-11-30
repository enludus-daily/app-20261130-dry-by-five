import SwiftUI

/// ベランダを横から見た並び（列の位置・道具の枠・物干しざお・手すり）。画面のボタンと絵が同じ値を使う
struct Stage {
    let size: CGSize
    let columns: Int

    var w: CGFloat { size.width }
    var h: CGFloat { size.height }
    var margin: CGFloat { max(14, w * 0.05) }
    var cw: CGFloat { (w - margin * 2) / CGFloat(max(1, columns)) }
    func x(_ c: Int) -> CGFloat { margin + (CGFloat(c) + 0.5) * cw }
    func xUnits(_ u: Double) -> CGFloat { margin + CGFloat(u) * cw }
    var cloudY: CGFloat { h * 0.12 }
    var slotY: CGFloat { h * 0.27 }
    var slotSize: CGFloat { min(cw * 0.84, h * 0.12) }
    var poleY: CGFloat { h * 0.395 }
    var garmentH: CGFloat { h * 0.36 }
    var gaugeY: CGFloat { poleY + garmentH + h * 0.03 }
    var railTop: CGFloat { h * 0.875 }

    /// 列のタップの範囲（枠から服の下まで）
    func columnRect(_ c: Int) -> CGRect {
        CGRect(x: x(c) - cw / 2, y: slotY - slotSize * 0.65, width: cw, height: gaugeY - slotY + slotSize * 0.65 + 12)
    }
}

/// ベランダの絵（Canvas）。毎こま描くのは服のゆれと扇風機の羽の角度だけ。形は値から決まる
struct BalconyCanvas: View {
    var sim: Sim
    var balcony: Balcony
    var pattern: Int = 0
    var time: Double = 0
    var hint: Int? = nil
    var flewAt: [Int: Int] = [:]
    var hitAt: [Int: Int] = [:]
    var placedAt: [Int: Int] = [:]
    var evening: Double? = nil

    var body: some View {
        Canvas(rendersAsynchronously: false) { ctx, size in
            let st = Stage(size: size, columns: sim.columns)
            drawSky(&ctx, st)
            drawSun(&ctx, st)
            drawScenery(&ctx, st)
            drawPoleStands(&ctx, st)
            drawGust(&ctx, st)
            for c in 0..<sim.columns { drawGarment(&ctx, st, c) }
            drawPole(&ctx, st)
            for c in 0..<sim.columns { drawSlot(&ctx, st, c) }
            drawClouds(&ctx, st)
            drawPollen(&ctx, st)
            drawBirds(&ctx, st)
            for c in 0..<sim.columns { drawGauge(&ctx, st, c) }
            drawRailing(&ctx, st)
        }
        .accessibilityHidden(true)
    }

    private var minute: Int { sim.minute }
    /// 夕方の度合い（15:30 から 17:00 にかけて 0→1）
    private var dusk: Double { evening ?? max(0, min(1, Double(minute - 390) / 90)) }

    private func mix(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let ra = a.resolve(in: EnvironmentValues()), rb = b.resolve(in: EnvironmentValues())
        let k = Float(max(0, min(1, t)))
        return Color(.sRGB, red: Double(ra.red + (rb.red - ra.red) * k), green: Double(ra.green + (rb.green - ra.green) * k),
                     blue: Double(ra.blue + (rb.blue - ra.blue) * k), opacity: Double(ra.opacity + (rb.opacity - ra.opacity) * k))
    }

    // MARK: 空・お日さま・景色

    private func drawSky(_ ctx: inout GraphicsContext, _ st: Stage) {
        let top = mix(Theme.skyTop, Theme.eveningTop, dusk)
        let bottom = mix(Theme.skyBottom, Theme.eveningBottom, dusk)
        ctx.fill(Path(CGRect(origin: .zero, size: st.size)),
                 with: .linearGradient(Gradient(colors: [top, bottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: st.railTop)))
        // 遠くの白い雲（飾り。決まった位置）
        for (i, f) in [(0.18, 0.07), (0.62, 0.05), (0.86, 0.11)].enumerated() {
            let cx = st.w * f.0 + CGFloat(sin(time * 0.05 + Double(i))) * 6
            puff(&ctx, CGPoint(x: cx, y: st.h * f.1 + 6), width: st.w * 0.16, color: Color.white.opacity(0.55 - dusk * 0.3))
        }
    }

    private func drawSun(_ ctx: inout GraphicsContext, _ st: Stage) {
        let k = Double(minute) / Double(Rules.dayLength)
        let x = st.w * (0.1 + 0.8 * k)
        let y = st.h * 0.2 - st.h * 0.13 * sin(Double.pi * k)
        let r = st.w * 0.055
        ctx.fill(Path(ellipseIn: CGRect(x: x - r * 2, y: y - r * 2, width: r * 4, height: r * 4)), with: .color(Theme.sun.opacity(0.22)))
        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(mix(Theme.sun, Color(hex: 0xFF8A4C), dusk)))
    }

    private func drawScenery(_ ctx: inout GraphicsContext, _ st: Stage) {
        let base = st.railTop
        let far = mix(Color(hex: 0xA9CBE6), Color(hex: 0xC99A9A), dusk)
        let near = mix(Color(hex: 0x8FB6D8), Color(hex: 0xA57E8C), dusk)
        var r = SeededRandom(seed: UInt64(balcony.index) &* 31 &+ 7)
        switch balcony.scenery {
        case .city, .rooftop:
            var x: CGFloat = -10
            let lowFactor: CGFloat = balcony.scenery == .rooftop ? 0.55 : 1
            while x < st.w {
                let bw = st.w * CGFloat(0.09 + r.unit() * 0.08)
                let bh = st.h * CGFloat(0.12 + r.unit() * 0.18) * lowFactor
                let rect = CGRect(x: x, y: base - bh, width: bw, height: bh)
                ctx.fill(Path(rect), with: .color(r.unit() < 0.5 ? far : near))
                // 窓
                var wy = rect.minY + 8
                while wy < base - 8 {
                    var wx = rect.minX + 5
                    while wx < rect.maxX - 6 {
                        ctx.fill(Path(CGRect(x: wx, y: wy, width: 4, height: 5)), with: .color(Color.white.opacity(0.45)))
                        wx += 9
                    }
                    wy += 11
                }
                x += bw + 3
            }
            if balcony.scenery == .rooftop {
                // 給水塔
                let tx = st.w * 0.78
                ctx.fill(Path(CGRect(x: tx, y: base - st.h * 0.2, width: st.w * 0.1, height: st.h * 0.08)), with: .color(Color(hex: 0x6E8FAE)))
                for k in 0..<3 {
                    var p = Path()
                    p.move(to: CGPoint(x: tx + CGFloat(k) * st.w * 0.05, y: base - st.h * 0.12))
                    p.addLine(to: CGPoint(x: tx + CGFloat(k) * st.w * 0.05, y: base))
                    ctx.stroke(p, with: .color(Color(hex: 0x6E8FAE)), lineWidth: 2)
                }
            }
        case .garden:
            for i in 0..<6 {
                let cx = st.w * (CGFloat(i) / 5) + CGFloat(r.unit() * 20)
                let rr = st.h * CGFloat(0.07 + r.unit() * 0.05)
                ctx.fill(Path(ellipseIn: CGRect(x: cx - rr, y: base - rr * 2.2, width: rr * 2, height: rr * 2)), with: .color(mix(Color(hex: 0x6DBE7B), Color(hex: 0x8A8A5E), dusk)))
                ctx.fill(Path(CGRect(x: cx - 3, y: base - rr * 0.5, width: 6, height: rr * 0.5)), with: .color(Theme.woodDeep))
            }
            // 生け垣
            ctx.fill(Path(roundedRect: CGRect(x: -10, y: base - st.h * 0.06, width: st.w + 20, height: st.h * 0.07), cornerRadius: 12), with: .color(Color(hex: 0x4FA466)))
        case .seaside:
            let sea = CGRect(x: 0, y: base - st.h * 0.14, width: st.w, height: st.h * 0.14)
            ctx.fill(Path(sea), with: .linearGradient(Gradient(colors: [mix(Color(hex: 0x2F8FD0), Color(hex: 0x7A6FA8), dusk), Color(hex: 0x6FC3E8)]),
                                                     startPoint: CGPoint(x: 0, y: sea.minY), endPoint: CGPoint(x: 0, y: sea.maxY)))
            for k in 0..<5 {
                var p = Path()
                let y = sea.minY + 10 + CGFloat(k) * 9
                p.move(to: CGPoint(x: st.w * 0.1 + CGFloat(k * 37 % 90), y: y))
                p.addLine(to: CGPoint(x: st.w * 0.1 + CGFloat(k * 37 % 90) + 30, y: y))
                ctx.stroke(p, with: .color(Color.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            // ヨット
            let bx = st.w * 0.7 + CGFloat(sin(time * 0.1)) * 8
            var sail = Path()
            sail.move(to: CGPoint(x: bx, y: sea.minY - 28))
            sail.addLine(to: CGPoint(x: bx + 18, y: sea.minY - 2))
            sail.addLine(to: CGPoint(x: bx, y: sea.minY - 2))
            sail.closeSubpath()
            ctx.fill(sail, with: .color(.white))
            ctx.fill(Path(roundedRect: CGRect(x: bx - 12, y: sea.minY - 2, width: 34, height: 6), cornerRadius: 3), with: .color(Theme.bad))
        case .hills:
            for (k, col) in [(0, far), (1, near)] {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: base))
                let steps = 24
                for i in 0...steps {
                    let x = st.w * CGFloat(i) / CGFloat(steps)
                    let y = base - st.h * (0.12 + 0.07 * CGFloat(k)) - st.h * 0.05 * CGFloat(sin(Double(i) * 0.5 + Double(k) * 2))
                    p.addLine(to: CGPoint(x: x, y: y))
                }
                p.addLine(to: CGPoint(x: st.w, y: base))
                p.closeSubpath()
                ctx.fill(p, with: .color(mix(k == 0 ? Color(hex: 0x8CC9A0) : Color(hex: 0x5DAF7A), col, 0.25 + dusk * 0.5)))
            }
        }
    }

    // MARK: 物干し

    private func drawPoleStands(_ ctx: inout GraphicsContext, _ st: Stage) {
        for x in [st.margin * 0.5, st.w - st.margin * 0.5] {
            var p = Path()
            p.move(to: CGPoint(x: x, y: st.poleY - 6))
            p.addLine(to: CGPoint(x: x, y: st.railTop))
            ctx.stroke(p, with: .color(Color(hex: 0x9AAABB)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    private func drawPole(_ ctx: inout GraphicsContext, _ st: Stage) {
        let rect = CGRect(x: st.margin * 0.2, y: st.poleY - 4, width: st.w - st.margin * 0.4, height: 8)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .linearGradient(Gradient(colors: [Color(hex: 0xE9F1F7), Color(hex: 0x8FA3B8)]),
                                                                                 startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
        // 洗濯ばさみ
        for c in 0..<sim.columns where sim.pins[c] && !sim.flown[c] && !sim.inside[c] {
            let x = st.x(c)
            for dx in [-st.cw * 0.22, st.cw * 0.22] {
                let r = CGRect(x: x + dx - 4, y: st.poleY - 10, width: 8, height: 20)
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(Theme.wood))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(Theme.woodDeep), lineWidth: 1.2)
            }
        }
    }

    private func garmentPath(_ g: Garment, in r: CGRect) -> Path {
        var p = Path()
        switch g {
        case .shirt:
            let sw = r.width * 0.22
            p.move(to: CGPoint(x: r.minX + sw, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - sw, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.12))
            p.addLine(to: CGPoint(x: r.maxX - sw * 0.4, y: r.minY + r.height * 0.34))
            p.addLine(to: CGPoint(x: r.maxX - sw, y: r.minY + r.height * 0.28))
            p.addLine(to: CGPoint(x: r.maxX - sw, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + sw, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + sw, y: r.minY + r.height * 0.28))
            p.addLine(to: CGPoint(x: r.minX + sw * 0.4, y: r.minY + r.height * 0.34))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.12))
            p.closeSubpath()
        case .towel:
            p.addRoundedRect(in: CGRect(x: r.minX + r.width * 0.1, y: r.minY, width: r.width * 0.8, height: r.height * 0.85), cornerSize: CGSize(width: 5, height: 5))
        case .socks:
            for (k, dx) in [r.width * 0.12, r.width * 0.55].enumerated() {
                let sw = r.width * 0.3
                let top = r.minY + CGFloat(k) * 6
                p.move(to: CGPoint(x: r.minX + dx, y: top))
                p.addLine(to: CGPoint(x: r.minX + dx + sw, y: top))
                p.addLine(to: CGPoint(x: r.minX + dx + sw, y: r.minY + r.height * 0.45))
                p.addQuadCurve(to: CGPoint(x: r.minX + dx + sw * 1.3, y: r.minY + r.height * 0.6),
                               control: CGPoint(x: r.minX + dx + sw * 1.4, y: r.minY + r.height * 0.48))
                p.addLine(to: CGPoint(x: r.minX + dx, y: r.minY + r.height * 0.62))
                p.closeSubpath()
            }
        case .sheet:
            p.move(to: CGPoint(x: r.minX - r.width * 0.04, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX + r.width * 0.04, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX + r.width * 0.04, y: r.maxY))
            let waves = 3
            for i in 0..<waves {
                let x0 = r.maxX + r.width * 0.04 - (r.width * 1.08) * CGFloat(i) / CGFloat(waves)
                let x1 = r.maxX + r.width * 0.04 - (r.width * 1.08) * CGFloat(i + 1) / CGFloat(waves)
                p.addQuadCurve(to: CGPoint(x: x1, y: r.maxY), control: CGPoint(x: (x0 + x1) / 2, y: r.maxY - 8))
            }
            p.closeSubpath()
        case .pants:
            let leg = r.width * 0.3
            p.move(to: CGPoint(x: r.minX + r.width * 0.15, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.15, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.12, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.12 - leg, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.32))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.12 + leg, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.12, y: r.maxY))
            p.closeSubpath()
        }
        return p
    }

    private func garmentRect(_ st: Stage, _ c: Int) -> CGRect {
        let g = sim.plan.garments[c]
        let hk: CGFloat = switch g {
        case .socks: 0.55
        case .shirt: 0.8
        case .towel: 0.9
        case .sheet: 1.0
        case .pants: 0.95
        }
        let wk: CGFloat = g == .sheet ? 0.96 : 0.82
        return CGRect(x: st.x(c) - st.cw * wk / 2, y: st.poleY, width: st.cw * wk, height: st.garmentH * hk)
    }

    private func drawGarment(_ ctx: inout GraphicsContext, _ st: Stage, _ c: Int) {
        if sim.inside[c] {
            // 取り込んだ：ハンガーだけ
            var hanger = Path()
            hanger.move(to: CGPoint(x: st.x(c) - st.cw * 0.25, y: st.poleY + 14))
            hanger.addLine(to: CGPoint(x: st.x(c), y: st.poleY + 2))
            hanger.addLine(to: CGPoint(x: st.x(c) + st.cw * 0.25, y: st.poleY + 14))
            ctx.stroke(hanger, with: .color(Theme.inkSoft.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            return
        }
        let g = sim.plan.garments[c]
        var rect = garmentRect(st, c)
        var angle = sin(time * 1.7 + Double(c) * 0.9) * 0.045
        var alpha = 1.0
        if sim.flown[c] {
            guard let at = flewAt[c] else { return }
            let k = Double(minute - at) / 25
            guard k < 1 else { return }
            rect = rect.offsetBy(dx: st.w * 0.35 * k, dy: -st.h * 0.5 * k)
            angle += k * 4
            alpha = 1 - k
        }
        if let at = hitAt[c], minute - at < 4 {
            rect = rect.offsetBy(dx: CGFloat(sin(Double(minute - at) * 4 + time * 30)) * 3, dy: 0)
        }
        let r = sim.ratio(c)
        let dry = sim.isDry(c)
        let base = Theme.garment(g)
        // 濡れているほど暗く青く、乾くと明るくふくらむ
        let wet = mix(base, Color(hex: 0x24456B), 0.3)
        let color = dry ? mix(base, .white, 0.12) : mix(wet, base, r)
        var layer = ctx
        layer.opacity = alpha
        let pivot = CGPoint(x: rect.midX, y: st.poleY)
        layer.translateBy(x: pivot.x, y: pivot.y)
        layer.rotate(by: .radians(angle))
        if dry { layer.scaleBy(x: 1.05, y: 1.03) }
        layer.translateBy(x: -pivot.x, y: -pivot.y)
        let path = garmentPath(g, in: rect)
        layer.fill(path.offsetBy(dx: 2, dy: 3), with: .color(Theme.ink.opacity(0.12)))
        layer.fill(path, with: .color(color))
        // 柄（Pro）
        if pattern > 0 {
            var inner = layer
            inner.clip(to: path)
            let line = Color.white.opacity(g == .sheet ? 0 : 0.35)
            let patColor = g == .sheet ? Theme.garment(.shirt).opacity(0.3) : line
            switch pattern {
            case 1:
                var y = rect.minY + 6
                while y < rect.maxY {
                    inner.fill(Path(CGRect(x: rect.minX - 10, y: y, width: rect.width + 20, height: 4)), with: .color(patColor))
                    y += 10
                }
            case 2:
                var x = rect.minX + 4
                while x < rect.maxX {
                    inner.fill(Path(CGRect(x: x, y: rect.minY, width: 3, height: rect.height)), with: .color(patColor))
                    x += 9
                }
                var y = rect.minY + 4
                while y < rect.maxY {
                    inner.fill(Path(CGRect(x: rect.minX, y: y, width: rect.width, height: 3)), with: .color(patColor))
                    y += 9
                }
            default:
                var k = 0
                var y = rect.minY + 8
                while y < rect.maxY {
                    var x = rect.minX + (k % 2 == 0 ? 6 : 12)
                    while x < rect.maxX {
                        for a in 0..<4 {
                            let ang = Double(a) * .pi / 2
                            inner.fill(Path(ellipseIn: CGRect(x: x + CGFloat(cos(ang)) * 2.5 - 2, y: y + CGFloat(sin(ang)) * 2.5 - 2, width: 4, height: 4)), with: .color(patColor))
                        }
                        x += 13
                    }
                    y += 12
                    k += 1
                }
            }
        }
        if g == .towel {
            let band = CGRect(x: rect.minX + rect.width * 0.1, y: rect.minY + rect.height * 0.62, width: rect.width * 0.8, height: 5)
            layer.fill(Path(band), with: .color(Color.white.opacity(0.6)))
        }
        layer.stroke(path, with: .color(Theme.ink.opacity(0.55)), lineWidth: 1.3)
        // 鳥のふん
        if sim.rewashed[c] > 0 && r < 0.35 {
            layer.fill(Path(ellipseIn: CGRect(x: rect.midX - 5, y: rect.minY + rect.height * 0.3, width: 10, height: 8)), with: .color(Color(hex: 0xF2F2EA)))
            layer.fill(Path(ellipseIn: CGRect(x: rect.midX - 2, y: rect.minY + rect.height * 0.3 + 2, width: 4, height: 4)), with: .color(Color(hex: 0x7A6A4E)))
        }
        // 花粉
        if sim.pollened[c] {
            for k in 0..<5 {
                layer.fill(Path(ellipseIn: CGRect(x: rect.minX + rect.width * CGFloat(0.2 + 0.15 * Double(k)), y: rect.minY + rect.height * CGFloat(0.25 + 0.11 * Double(k % 3)), width: 4, height: 4)),
                           with: .color(Theme.pollen))
            }
        }
        // 乾いたきらめき
        if dry {
            let sx = rect.maxX - 6, sy = rect.minY + 10
            var spark = Path()
            spark.move(to: CGPoint(x: sx, y: sy - 6)); spark.addLine(to: CGPoint(x: sx, y: sy + 6))
            spark.move(to: CGPoint(x: sx - 6, y: sy)); spark.addLine(to: CGPoint(x: sx + 6, y: sy))
            layer.stroke(spark, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private func drawSlot(_ ctx: inout GraphicsContext, _ st: Stage, _ c: Int) {
        let s = st.slotSize
        var rect = CGRect(x: st.x(c) - s / 2, y: st.slotY - s / 2, width: s, height: s)
        guard let tool = sim.tools[c] else {
            let isHint = hint == c
            let path = Path(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerRadius: 10)
            if isHint {
                ctx.fill(path, with: .color(Theme.sun.opacity(0.55)))
                ctx.stroke(path, with: .color(Theme.sunDeep), style: StrokeStyle(lineWidth: 3))
            } else {
                ctx.fill(path, with: .color(Color.white.opacity(0.18)))
                ctx.stroke(path, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.6, dash: [5, 4]))
            }
            // 枠と物干しざおをつなぐ細い線
            return
        }
        if let at = placedAt[c], minute - at < 3 {
            rect = rect.insetBy(dx: -4, dy: -4).offsetBy(dx: 0, dy: -3)
        }
        switch tool {
        case .umbrella:
            let cx = rect.midX
            var handle = Path()
            handle.move(to: CGPoint(x: cx, y: rect.midY))
            handle.addLine(to: CGPoint(x: cx, y: st.poleY - 4))
            ctx.stroke(handle, with: .color(Theme.woodDeep), lineWidth: 2.5)
            let cw = st.cw * 1.0
            let canopy = CGRect(x: cx - cw / 2, y: rect.minY + rect.height * 0.12, width: cw, height: rect.height * 0.8)
            var p = Path()
            p.move(to: CGPoint(x: canopy.minX, y: canopy.midY))
            p.addQuadCurve(to: CGPoint(x: canopy.maxX, y: canopy.midY), control: CGPoint(x: canopy.midX, y: canopy.minY - canopy.height * 0.45))
            let scallops = 4
            for i in 0..<scallops {
                let x0 = canopy.maxX - canopy.width * CGFloat(i) / CGFloat(scallops)
                let x1 = canopy.maxX - canopy.width * CGFloat(i + 1) / CGFloat(scallops)
                p.addQuadCurve(to: CGPoint(x: x1, y: canopy.midY), control: CGPoint(x: (x0 + x1) / 2, y: canopy.midY - 7))
            }
            p.closeSubpath()
            ctx.fill(p, with: .color(Color(hex: 0xE5533D)))
            var inner = ctx
            inner.clip(to: p)
            for i in stride(from: 1, to: scallops, by: 2) {
                let x0 = canopy.minX + canopy.width * CGFloat(i) / CGFloat(scallops)
                var wedge = Path()
                wedge.move(to: CGPoint(x: canopy.midX, y: canopy.minY - 4))
                wedge.addLine(to: CGPoint(x: x0, y: canopy.midY + 2))
                wedge.addLine(to: CGPoint(x: x0 + canopy.width / CGFloat(scallops), y: canopy.midY + 2))
                wedge.closeSubpath()
                inner.fill(wedge, with: .color(.white))
            }
            ctx.stroke(p, with: .color(Theme.ink.opacity(0.6)), lineWidth: 1.3)
        case .scarecrow:
            let cx = rect.midX
            var pole = Path()
            pole.move(to: CGPoint(x: cx, y: rect.minY + rect.height * 0.3))
            pole.addLine(to: CGPoint(x: cx, y: st.poleY - 4))
            pole.move(to: CGPoint(x: cx - rect.width * 0.42, y: rect.midY + 2))
            pole.addLine(to: CGPoint(x: cx + rect.width * 0.42, y: rect.midY + 2))
            ctx.stroke(pole, with: .color(Theme.woodDeep), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            // 服
            ctx.fill(Path(roundedRect: CGRect(x: cx - rect.width * 0.22, y: rect.midY - 2, width: rect.width * 0.44, height: rect.height * 0.36), cornerRadius: 4), with: .color(Color(hex: 0x3D7BD9)))
            // 顔
            let hr = rect.width * 0.17
            let head = CGRect(x: cx - hr, y: rect.minY + rect.height * 0.18, width: hr * 2, height: hr * 2)
            ctx.fill(Path(ellipseIn: head), with: .color(Theme.woodSoft))
            ctx.stroke(Path(ellipseIn: head), with: .color(Theme.woodDeep), lineWidth: 1.2)
            ctx.fill(Path(ellipseIn: CGRect(x: head.midX - hr * 0.45, y: head.midY - 2, width: 3, height: 3)), with: .color(Theme.ink))
            ctx.fill(Path(ellipseIn: CGRect(x: head.midX + hr * 0.25, y: head.midY - 2, width: 3, height: 3)), with: .color(Theme.ink))
            // 麦わら帽子
            ctx.fill(Path(ellipseIn: CGRect(x: cx - hr * 1.7, y: head.minY - 2, width: hr * 3.4, height: hr * 0.8)), with: .color(Theme.sun))
            ctx.fill(Path(roundedRect: CGRect(x: cx - hr * 0.9, y: head.minY - hr * 0.8, width: hr * 1.8, height: hr * 1.1), cornerRadius: 4), with: .color(Theme.sun))
            ctx.fill(Path(CGRect(x: cx - hr * 0.9, y: head.minY - 2, width: hr * 1.8, height: 3)), with: .color(Theme.bad))
        case .fan:
            let cx = rect.midX, cy = rect.midY - 2
            var stand = Path()
            stand.move(to: CGPoint(x: cx, y: cy))
            stand.addLine(to: CGPoint(x: cx, y: st.poleY - 4))
            ctx.stroke(stand, with: .color(Color(hex: 0x5D7A96)), lineWidth: 3)
            let fr = rect.width * 0.42
            let guardRect = CGRect(x: cx - fr, y: cy - fr, width: fr * 2, height: fr * 2)
            ctx.fill(Path(ellipseIn: guardRect), with: .color(Color(hex: 0xDFF3FF)))
            let spin = time * 9
            for k in 0..<3 {
                let a = spin + Double(k) * 2 * .pi / 3
                var blade = Path()
                blade.move(to: CGPoint(x: cx, y: cy))
                blade.addQuadCurve(to: CGPoint(x: cx + CGFloat(cos(a + 0.5)) * fr * 0.85, y: cy + CGFloat(sin(a + 0.5)) * fr * 0.85),
                                   control: CGPoint(x: cx + CGFloat(cos(a)) * fr * 0.95, y: cy + CGFloat(sin(a)) * fr * 0.95))
                blade.closeSubpath()
                ctx.fill(blade, with: .color(Color(hex: 0x4FB0E8)))
            }
            ctx.stroke(Path(ellipseIn: guardRect), with: .color(Color(hex: 0x5D7A96)), lineWidth: 2)
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6)), with: .color(Color(hex: 0x5D7A96)))
        }
    }

    // MARK: 雲・花粉・鳥・風

    private func puff(_ ctx: inout GraphicsContext, _ c: CGPoint, width: CGFloat, color: Color) {
        let r = width * 0.22
        var p = Path()
        p.addEllipse(in: CGRect(x: c.x - width / 2, y: c.y - r * 0.6, width: width, height: r * 1.6))
        p.addEllipse(in: CGRect(x: c.x - width * 0.32, y: c.y - r * 1.5, width: r * 2.2, height: r * 2.2))
        p.addEllipse(in: CGRect(x: c.x - width * 0.02, y: c.y - r * 1.9, width: r * 2.4, height: r * 2.4))
        ctx.fill(p, with: .color(color))
    }

    private func drawClouds(_ ctx: inout GraphicsContext, _ st: Stage) {
        let cover = sim.cover()
        for cl in sim.clouds where cl.active && !cl.gone {
            let x = st.xUnits(cl.x)
            let width = st.cw * CGFloat(Rules.cloudWidth) * 1.15
            let full = max(0.35, cl.water / max(1, cl.maxWater))
            // 雨
            let lo = cl.x - Rules.cloudWidth / 2, hi = cl.x + Rules.cloudWidth / 2
            for c in 0..<sim.columns where cover[c] > 0.3 {
                let cx0 = max(lo, Double(c)), cx1 = min(hi, Double(c + 1))
                let stop = sim.tools[c] == .umbrella ? st.slotY - st.slotSize * 0.25 : st.poleY + st.garmentH * 0.8
                var k = 0.0
                while k < 1 {
                    let ux = cx0 + (cx1 - cx0) * k
                    let sx = st.xUnits(ux)
                    let phase = (time * 1.6 + k * 7).truncatingRemainder(dividingBy: 1)
                    let y0 = st.cloudY + 18 + CGFloat(phase) * (stop - st.cloudY - 30)
                    var p = Path()
                    p.move(to: CGPoint(x: sx, y: y0))
                    p.addLine(to: CGPoint(x: sx - 3, y: min(stop, y0 + 14)))
                    ctx.stroke(p, with: .color(Theme.rain.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    k += 0.2
                }
                if sim.tools[c] == .umbrella {
                    // 傘ではじく
                    let sx = st.x(c)
                    ctx.fill(Path(ellipseIn: CGRect(x: sx - st.cw * 0.5, y: stop - 3, width: 5, height: 5)), with: .color(Theme.rain.opacity(0.6)))
                    ctx.fill(Path(ellipseIn: CGRect(x: sx + st.cw * 0.45, y: stop - 1, width: 5, height: 5)), with: .color(Theme.rain.opacity(0.6)))
                }
            }
            puff(&ctx, CGPoint(x: x + 3, y: st.cloudY + 5), width: width, color: Theme.ink.opacity(0.12))
            puff(&ctx, CGPoint(x: x, y: st.cloudY), width: width, color: mix(Color(hex: 0xC9D2DD), Theme.rainCloud, full))
            // 残りの雨（しずくの数）
            let drops = Int((cl.water / 30).rounded(.up))
            for d in 0..<min(4, drops) {
                let dx = x - CGFloat(min(4, drops) - 1) * 5 + CGFloat(d) * 10
                ctx.fill(Path(ellipseIn: CGRect(x: dx - 3, y: st.cloudY - 3, width: 6, height: 8)), with: .color(Color.white.opacity(0.85)))
            }
        }
    }

    private func drawPollen(_ ctx: inout GraphicsContext, _ st: Stage) {
        for (i, p) in sim.plan.pollen.enumerated() where p.start <= minute && minute < p.start + Rules.pollenLength {
            var r = SeededRandom(seed: UInt64(i * 97 + 5))
            let x0 = st.x(p.first) - st.cw / 2
            let wide = st.cw * CGFloat(Rules.pollenWidth)
            for _ in 0..<22 {
                let fx = CGFloat(r.unit()), fy = CGFloat(r.unit())
                let drift = CGFloat((time * 0.4 + Double(fy) * 3).truncatingRemainder(dividingBy: 1))
                let x = x0 + (fx * wide + drift * 30).truncatingRemainder(dividingBy: wide)
                let y = st.slotY + fy * (st.garmentH + st.poleY - st.slotY)
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 5)), with: .color(Theme.pollen.opacity(0.9)))
            }
        }
    }

    private func drawBirds(_ ctx: inout GraphicsContext, _ st: Stage) {
        for b in sim.plan.birds where b.start <= minute && minute < b.hit + 6 {
            let k = min(1, Double(minute - b.start) / Double(Rules.birdFlight))
            let scared = minute >= b.hit && sim.scarecrowNear(b.column)
            var x = st.xUnits(Double(sim.columns) + 0.6 - (Double(sim.columns) + 0.1 - Double(b.column)) * k)
            var y = st.h * 0.08 + (st.slotY - st.h * 0.02 - st.h * 0.08) * CGFloat(k)
            if minute >= b.hit {
                // 追いはらわれる・去っていく
                let after = Double(minute - b.hit) / 6
                x += CGFloat(after) * st.w * 0.4
                y -= CGFloat(after) * st.h * 0.25
            }
            let flap = sin(time * 14 + Double(b.column)) * 0.5 + 0.5
            let r: CGFloat = 11
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.85, width: r * 2, height: r * 1.7)), with: .color(Color(hex: 0x3A4A5E)))
            var wing = Path()
            wing.move(to: CGPoint(x: x - 2, y: y - 2))
            wing.addLine(to: CGPoint(x: x + 10, y: y - 2 - CGFloat(flap) * 12))
            wing.addLine(to: CGPoint(x: x + 12, y: y + 3))
            wing.closeSubpath()
            ctx.fill(wing, with: .color(Color(hex: 0x52647A)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - r * 0.55, y: y - r * 0.4, width: 5, height: 5)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: x - r * 0.48, y: y - r * 0.3, width: 2.5, height: 2.5)), with: .color(Theme.ink))
            var beak = Path()
            beak.move(to: CGPoint(x: x - r * 0.95, y: y - 1))
            beak.addLine(to: CGPoint(x: x - r * 1.5, y: y + 2))
            beak.addLine(to: CGPoint(x: x - r * 0.9, y: y + 4))
            beak.closeSubpath()
            ctx.fill(beak, with: .color(Theme.sunDeep))
            if scared {
                ctx.draw(Text("!").font(Theme.title(16)).foregroundStyle(Theme.bad), at: CGPoint(x: x, y: y - r * 1.8))
            }
        }
    }

    private func drawGust(_ ctx: inout GraphicsContext, _ st: Stage) {
        let g = sim.plan.gust
        guard g.strength >= 1, minute >= g.time - Rules.gustWarning, minute <= g.time + 4 else { return }
        let strong = minute >= g.time - 3
        let lines = strong ? 9 : 4
        for i in 0..<lines {
            let y = st.h * (0.22 + 0.06 * Double(i))
            let phase = CGFloat((time * (strong ? 1.6 : 0.8) + Double(i) * 0.37).truncatingRemainder(dividingBy: 1))
            let x = st.w * (1.1 - phase * 1.4)
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x + st.w * 0.25, y: y), control: CGPoint(x: x + st.w * 0.12, y: y - 8))
            ctx.stroke(p, with: .color(Color.white.opacity(strong ? 0.9 : 0.55)), style: StrokeStyle(lineWidth: strong ? 3 : 2, lineCap: .round))
        }
    }

    // MARK: 乾きのゲージ・手すり

    private func drawGauge(_ ctx: inout GraphicsContext, _ st: Stage, _ c: Int) {
        guard !sim.flown[c] else { return }
        let w = min(st.cw * 0.7, 46)
        let rect = CGRect(x: st.x(c) - w / 2, y: st.gaugeY, width: w, height: 8)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Theme.tag))
        let r = sim.ratio(c)
        let fill = sim.isDry(c) ? Theme.good : (sim.wetNow[c] ? Theme.rain : Theme.sunDeep)
        ctx.fill(Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: max(4, rect.width * CGFloat(r)), height: rect.height), cornerRadius: 4), with: .color(fill))
        ctx.stroke(Path(roundedRect: rect, cornerRadius: 4), with: .color(Theme.ink.opacity(0.7)), lineWidth: 1.2)
    }

    private func drawRailing(_ ctx: inout GraphicsContext, _ st: Stage) {
        let top = st.railTop
        let wall: Color = switch balcony.scenery {
        case .garden, .hills: Color(hex: 0xC98F57)
        case .seaside: Color(hex: 0xF1EDE3)
        default: Color(hex: 0xE7EDF2)
        }
        let line: Color = switch balcony.scenery {
        case .garden, .hills: Theme.woodDeep
        default: Color(hex: 0x8C9DB0)
        }
        ctx.fill(Path(CGRect(x: 0, y: top, width: st.w, height: st.h - top)), with: .color(mix(wall, Color(hex: 0xC48A73), dusk * 0.4)))
        ctx.fill(Path(roundedRect: CGRect(x: -4, y: top - 6, width: st.w + 8, height: 10), cornerRadius: 5), with: .color(line))
        var x: CGFloat = 10
        while x < st.w {
            ctx.fill(Path(CGRect(x: x, y: top + 4, width: 3, height: st.h - top - 4)), with: .color(line.opacity(0.35)))
            x += 18
        }
        // 壁の目地と、手すりに掛けた布団たたき・洗濯かご
        for k in 1..<3 {
            let y = top + (st.h - top) * CGFloat(k) / 3
            ctx.fill(Path(CGRect(x: 0, y: y, width: st.w, height: 1.5)), with: .color(line.opacity(0.25)))
        }
        let bx = st.w * 0.8
        let basket = CGRect(x: bx, y: top - 20, width: st.w * 0.12, height: 22)
        ctx.fill(Path(roundedRect: basket, cornerRadius: 5), with: .color(Color(hex: 0x6FB7E0)))
        var weave = Path()
        var wx = basket.minX + 5
        while wx < basket.maxX - 3 {
            weave.move(to: CGPoint(x: wx, y: basket.minY + 4))
            weave.addLine(to: CGPoint(x: wx, y: basket.maxY - 3))
            wx += 6
        }
        ctx.stroke(weave, with: .color(Color.white.opacity(0.6)), lineWidth: 1.5)
        ctx.fill(Path(ellipseIn: CGRect(x: basket.minX + 4, y: basket.minY - 6, width: basket.width * 0.5, height: 10)), with: .color(Theme.garment(.towel)))
        // 植木鉢
        let px = st.w * 0.08
        ctx.fill(Path(roundedRect: CGRect(x: px, y: top - 22, width: 20, height: 18), cornerRadius: 3), with: .color(Color(hex: 0xC8683C)))
        ctx.fill(Path(ellipseIn: CGRect(x: px - 4, y: top - 40, width: 16, height: 20)), with: .color(Theme.good))
        ctx.fill(Path(ellipseIn: CGRect(x: px + 8, y: top - 44, width: 16, height: 22)), with: .color(Color(hex: 0x4FB878)))
    }
}
