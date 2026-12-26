import SwiftUI

/// Decorative landscape shared across locations and weather states.
struct Landscape: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 1920, y: size.height / 1080)
            let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
            let sky = Gradient(colors: [Color(0x10233f), Color(0x526699), Color(0xdb8b87), Color(0xffc884)])
            context.fill(Path(bounds), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 575)))
            let sun = CGPoint(x: 1460, y: 410)
            context.fill(Path(bounds), with: .radialGradient(
                Gradient(colors: [Color(0xffae5d), Color(0xffb75a).opacity(0)]),
                center: sun, startRadius: 80, endRadius: 490))
            context.fill(Path(ellipseIn: CGRect(x: 1335, y: 285, width: 250, height: 250)),
                         with: .color(Color(0xffe4ac)))

            // Layered ridges taper into a valley under the sun.
            func ridge(_ colour: Int, _ heights: [CGFloat], roughness: CGFloat) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: 1080))
                for x in stride(from: 0, through: 1920, by: 3) {
                    let t = CGFloat(x) / 1920 * CGFloat(heights.count - 1)
                    let i = min(Int(t), heights.count - 2)
                    let h = heights[i] + (heights[i+1] - heights[i]) * (t - CGFloat(i))
                    let u = CGFloat(x)
                    let detail = sin(u / 28) + sin(u / 13) * 0.5 + sin(u / 6) * 0.3 + sin(u) * 0.13
                    path.addLine(to: CGPoint(x: u, y: h + roughness * detail))
                }
                path.addLine(to: CGPoint(x: 1920, y: 1080))
                context.fill(path, with: .color(Color(colour)))
            }
            ridge(0xb27278, [390, 320, 380, 420, 360, 450, 425, 495, 515, 465, 412], roughness: 6)
            ridge(0x865e78, [405, 380, 420, 370, 430, 485, 465, 525, 540, 480, 430], roughness: 5)
            ridge(0x554f71, [330, 410, 460, 435, 510, 490, 535, 575, 560, 510, 450], roughness: 4)
            ridge(0x303f60, [410, 480, 445, 520, 500, 570, 590, 625, 610, 540, 495], roughness: 5)
            ridge(0x172a44, [430, 485, 530, 510, 560, 605, 655, 680, 655, 580, 520], roughness: 4)
            context.fill(Path(bounds), with: .linearGradient(
                Gradient(colors: [Color(0x081b31).opacity(0.94), Color(0x10233f).opacity(0)]),
                startPoint: CGPoint(x: 150, y: 0), endPoint: CGPoint(x: 1240, y: 0)))
            context.fill(Path(bounds), with: .linearGradient(
                Gradient(colors: [.clear, Color(0x071528)]),
                startPoint: CGPoint(x: 0, y: 510), endPoint: CGPoint(x: 0, y: 1000)))
        }
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(_ rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}
