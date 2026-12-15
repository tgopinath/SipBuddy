import SwiftUI

/// A little potted plant that grows as today's water adds up and flowers at the goal.
struct PlantView: View {
    var progress: Double
    var accent: Color

    private static let leaf = Color(red: 0.30, green: 0.72, blue: 0.42)
    private static let leafDark = Color(red: 0.20, green: 0.56, blue: 0.33)
    private static let pot = Color(red: 0.86, green: 0.50, blue: 0.36)
    private static let soil = Color(red: 0.42, green: 0.29, blue: 0.22)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let stage = PlantStage(progress: progress)
            let potH = h * 0.30
            let groundY = h - potH
            // The stem grows smoothly with progress, up to 60% of the height.
            let stemH = stage == .seed ? 0 : max(h * 0.08, h * 0.6 * min(progress, 1))
            let topY = groundY - stemH

            ZStack {
                if stage >= .sprout {
                    Capsule()
                        .fill(Self.leafDark)
                        .frame(width: max(2, w * 0.06), height: stemH)
                        .position(x: w / 2, y: groundY - stemH / 2)
                    leafPair(w: w, y: topY + min(stemH * 0.2, 6), size: w * 0.20)
                }
                if stage >= .seedling {
                    leafPair(w: w, y: groundY - stemH * 0.35, size: w * 0.26)
                }
                if stage >= .growing {
                    leafPair(w: w, y: groundY - stemH * 0.65, size: w * 0.24)
                }
                if stage == .budding {
                    Ellipse().fill(accent.opacity(0.8))
                        .frame(width: w * 0.14, height: w * 0.2)
                        .position(x: w / 2, y: topY - w * 0.06)
                }
                if stage == .blooming {
                    flower(size: w * 0.42).position(x: w / 2, y: topY - w * 0.08)
                }
                // Pot
                Ellipse().fill(Self.soil)
                    .frame(width: w * 0.62, height: potH * 0.28)
                    .position(x: w / 2, y: groundY + potH * 0.1)
                PotShape().fill(Self.pot)
                    .frame(width: w * 0.66, height: potH * 0.85)
                    .position(x: w / 2, y: groundY + potH * 0.15 + potH * 0.85 / 2)
                RoundedRectangle(cornerRadius: 2).fill(Self.pot.opacity(0.85))
                    .frame(width: w * 0.74, height: potH * 0.22)
                    .position(x: w / 2, y: groundY + potH * 0.12)
                if stage == .seed {
                    Ellipse().fill(Color(red: 0.62, green: 0.46, blue: 0.30))
                        .frame(width: w * 0.12, height: w * 0.08)
                        .position(x: w / 2, y: groundY - w * 0.02)
                }
            }
        }
        .animation(.spring(response: 0.8, dampingFraction: 0.75), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Plant: \(PlantStage(progress: progress).title)")
    }

    private func leafPair(w: CGFloat, y: CGFloat, size: CGFloat) -> some View {
        ZStack {
            Ellipse().fill(Self.leaf)
                .frame(width: size, height: size * 0.5)
                .rotationEffect(.degrees(-25))
                .position(x: w / 2 - size * 0.48, y: y)
            Ellipse().fill(Self.leaf)
                .frame(width: size, height: size * 0.5)
                .rotationEffect(.degrees(25))
                .position(x: w / 2 + size * 0.48, y: y)
        }
    }

    private func flower(size: CGFloat) -> some View {
        ZStack {
            ForEach(0..<6, id: \.self) { i in
                Ellipse().fill(accent)
                    .frame(width: size * 0.34, height: size * 0.5)
                    .offset(y: -size * 0.24)
                    .rotationEffect(.degrees(Double(i) * 60))
            }
            Circle().fill(Color(red: 1.0, green: 0.82, blue: 0.30)).frame(width: size * 0.32)
        }
        .frame(width: size, height: size)
    }
}

private struct PotShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let inset = rect.width * 0.14
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + inset, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// One badge: emoji, title and either "Earned" or how far along you are.
struct BadgeTile: View {
    let badge: Achievement

    var body: some View {
        VStack(spacing: 6) {
            Text(badge.emoji)
                .font(.system(size: 22))
                .frame(width: 44, height: 44)
                .background(Circle().fill(badge.isEarned ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Theme.track)))
                .grayscale(badge.isEarned ? 0 : 1)
                .opacity(badge.isEarned ? 1 : 0.55)
            Text(badge.title)
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(badge.isEarned ? "Earned" : "\(Int((badge.progress * 100).rounded(.down)))%")
                .font(.system(size: 10.5))
                .foregroundStyle(badge.isEarned ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
        }
        .frame(maxWidth: .infinity)
        .help(badge.detail)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(badge.title). \(badge.detail) \(badge.isEarned ? "Earned" : "Not earned yet")")
    }
}
