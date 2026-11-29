import SwiftUI

struct EmptyFridgeView: View {
    let onStart: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                FridgeAnimation()
                    .frame(width: 170, height: 220)
                Text("Il frigo è vuoto").font(.title2.bold())
                Text("Quando torni dalla spesa tocca «Ho fatto la spesa»: ti chiederò un prodotto alla volta.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Inizia", action: onStart)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 6)
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
    }
}

/// Un frigo sorridente che sbatte le palpebre; ogni tanto apre la porta e mostra
/// i ripiani vuoti illuminati, con un filo di aria fredda che esce.
struct FridgeAnimation: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                drawFridge(
                    in: context, size: size,
                    open: Self.doorOpening(t),
                    mist: (t.truncatingRemainder(dividingBy: 2.4)) / 2.4,
                    blink: Self.blink(t),
                    dark: scheme == .dark
                )
            }
        }
        .accessibilityLabel("Un frigo vuoto")
    }

    private static func smooth(_ x: Double) -> Double {
        let c = min(max(x, 0), 1)
        return c * c * (3 - 2 * c)
    }

    /// Ciclo di 5,6 s: chiuso, si apre, resta aperto, si richiude.
    static func doorOpening(_ t: Double) -> Double {
        let p = t.truncatingRemainder(dividingBy: 5.6)
        switch p {
        case ..<1.5: return 0
        case ..<2.3: return smooth((p - 1.5) / 0.8)
        case ..<4.3: return 1
        case ..<4.9: return 1 - smooth((p - 4.3) / 0.6)
        default: return 0
        }
    }

    /// Apertura degli occhi (1 = aperti).
    static func blink(_ t: Double) -> Double {
        let p = t.truncatingRemainder(dividingBy: 3.7)
        switch p {
        case 3.35..<3.47: return 1 - 0.9 * (p - 3.35) / 0.12
        case 3.47..<3.62: return 0.1 + 0.9 * (p - 3.47) / 0.15
        default: return 1
        }
    }

    private func drawFridge(in ctx: GraphicsContext, size: CGSize, open: Double, mist: Double, blink: Double, dark: Bool) {
        let w = size.width, h = size.height
        let stroke: CGFloat = 3
        let open = CGFloat(open), blink = CGFloat(blink), mist = CGFloat(mist)

        let body = Palette.primaryContainer
        let outline = Palette.primary
        let face = Palette.onPrimaryContainer
        let interior = dark ? Color(light: 0x2E3326, dark: 0x2E3326) : Color(light: 0xFFFBEA, dark: 0xFFFBEA)
        let glow = dark ? Color(light: 0x5C5A3A, dark: 0x5C5A3A) : Color(light: 0xFFEFA8, dark: 0xFFEFA8)
        let shelf = Palette.outlineVariant
        let shade = Palette.outline
        let mistColor = dark ? Color(light: 0xCFEFFF, dark: 0xCFEFFF) : Color(light: 0x8FC9E8, dark: 0x8FC9E8)

        let left = w * 0.16, right = w * 0.84
        let top = h * 0.03, bottom = h * 0.92
        let bodyW = right - left, bodyH = bottom - top
        let split = top + bodyH * 0.33
        let cx = (left + right) / 2
        let bodyRect = CGRect(x: left, y: top, width: bodyW, height: bodyH)

        // piedini
        let footW = bodyW * 0.14
        for x in [left + bodyW * 0.12, right - bodyW * 0.12 - footW] {
            ctx.fill(Path(roundedRect: CGRect(x: x, y: bottom - 2, width: footW, height: h * 0.05), cornerRadius: 4),
                     with: .color(outline))
        }

        // corpo
        ctx.fill(Path(roundedRect: bodyRect, cornerRadius: 18), with: .color(body))

        // interno (visibile quando la porta si apre)
        let inset = stroke * 1.5
        let comp = CGRect(x: left + inset, y: split + inset, width: bodyW - inset * 2, height: bottom - inset - (split + inset))
        ctx.fill(Path(comp), with: .color(interior))
        ctx.fill(Path(comp), with: .radialGradient(
            Gradient(colors: [glow.opacity(Double(open)), interior.opacity(0)]),
            center: CGPoint(x: cx, y: comp.minY + comp.height * 0.1),
            startRadius: 0, endRadius: bodyW
        ))
        // ripiani vuoti
        for i in 1...2 {
            let y = comp.minY + comp.height * CGFloat(i) / 3
            var p = Path()
            p.move(to: CGPoint(x: comp.minX + 6, y: y))
            p.addLine(to: CGPoint(x: comp.maxX - 6, y: y))
            ctx.stroke(p, with: .color(shelf), style: StrokeStyle(lineWidth: stroke * 0.8, lineCap: .round))
        }
        // lampadina
        let bulb = Path(ellipseIn: CGRect(x: cx - 5, y: comp.minY + 3, width: 10, height: 10))
        ctx.fill(bulb, with: .color(shelf))
        ctx.fill(bulb, with: .color(glow.opacity(Double(open))))

        // porta: ruota sul cardine a sinistra (in vista frontale si restringe)
        let doorW = comp.width * (1 - open * 0.8)
        let door = Path(roundedRect: CGRect(x: comp.minX - inset / 2, y: comp.minY - inset / 2,
                                            width: doorW + inset, height: comp.height + inset), cornerRadius: 10)
        ctx.fill(door, with: .color(body))
        ctx.fill(door, with: .color(shade.opacity(Double(open) * 0.35)))
        ctx.stroke(door, with: .color(outline), lineWidth: stroke * 0.7)
        let handleX = comp.minX + doorW - 14 * (doorW / comp.width)
        var handle = Path()
        handle.move(to: CGPoint(x: handleX, y: comp.minY + 14))
        handle.addLine(to: CGPoint(x: handleX, y: comp.minY + 44))
        ctx.stroke(handle, with: .color(outline),
                   style: StrokeStyle(lineWidth: stroke * 1.4 * (0.4 + 0.6 * doorW / comp.width), lineCap: .round))

        // contorno e separazione freezer
        ctx.stroke(Path(roundedRect: bodyRect, cornerRadius: 18), with: .color(outline), lineWidth: stroke)
        var splitLine = Path()
        splitLine.move(to: CGPoint(x: left, y: split))
        splitLine.addLine(to: CGPoint(x: right, y: split))
        ctx.stroke(splitLine, with: .color(outline), lineWidth: stroke)
        var freezerHandle = Path()
        freezerHandle.move(to: CGPoint(x: right - 16, y: split - 30))
        freezerHandle.addLine(to: CGPoint(x: right - 16, y: split - 12))
        ctx.stroke(freezerHandle, with: .color(outline), style: StrokeStyle(lineWidth: stroke * 1.4, lineCap: .round))

        // faccina
        let eyeY = top + (split - top) * 0.42
        let eyeR: CGFloat = 4.5
        for x in [cx - bodyW * 0.15, cx + bodyW * 0.08] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - eyeR, y: eyeY - eyeR * blink, width: eyeR * 2, height: eyeR * 2 * blink)),
                     with: .color(face))
        }
        let mouthW = bodyW * 0.16
        let mouthCx = cx - bodyW * 0.035
        if open > 0.5 {
            // stupore: "o"
            let r = 5 * open
            ctx.stroke(Path(ellipseIn: CGRect(x: mouthCx - r, y: eyeY + 16 - r, width: r * 2, height: r * 2)),
                       with: .color(face), lineWidth: stroke * 0.9)
        } else {
            var smile = Path()
            smile.move(to: CGPoint(x: mouthCx - mouthW / 2, y: eyeY + 8))
            smile.addQuadCurve(to: CGPoint(x: mouthCx + mouthW / 2, y: eyeY + 8),
                               control: CGPoint(x: mouthCx, y: eyeY + 8 + mouthW * 0.55))
            ctx.stroke(smile, with: .color(face), style: StrokeStyle(lineWidth: stroke * 0.9, lineCap: .round))
        }

        // aria fredda che esce dalla porta aperta
        if open > 0.05 {
            for i in 0..<6 {
                let phase = (mist + CGFloat(i) / 6).truncatingRemainder(dividingBy: 1)
                let x = comp.minX + comp.width * (0.4 + 0.75 * phase) + sin(phase * 2 * .pi + CGFloat(i)) * 5
                let y = comp.minY + comp.height * (0.18 + CGFloat(i % 3) * 0.25) + phase * 18
                let alpha = min(max(open * (1 - phase) * 0.55, 0), 1)
                let r = 3 + 6 * phase
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(mistColor.opacity(Double(alpha))))
            }
        }
    }
}
