// Shared by the Apple Watch app and the two widget extensions (iPhone and watch): loading the glance
// with a last-good fallback, the palette, and the small views they all draw. System fonts only:
// the extensions don't carry Geist.
import BluelyticsCore
import Foundation
import SwiftUI

/// The device language as the apps use it (the iPhone app's own language choice isn't shared).
/// Same rule as `Settings.deviceLocale` (which is main-actor isolated): any Spanish is `es`.
var glanceLocale: AppLocale { Locale.preferredLanguages.first.map { $0.hasPrefix("es") } == true ? .es : .en }

enum GlanceLoader {
    private static let latestKey = "glance.latest"
    private static let recentKey = "glance.recent"

    /// Fresh data, or the last bodies that loaded (`stale`), or nil the first time without network.
    static func load(api: BluelyticsAPI = BluelyticsAPI(), defaults: UserDefaults = .standard) async -> (glance: Glance, stale: Bool)? {
        do {
            async let latest = api.fetch(.latest)
            async let recent = api.fetch(.recent)
            let bodies = try await (latest, recent)
            let glance = try Glance.of(latest: bodies.0, recent: bodies.1)
            defaults.set(bodies.0, forKey: latestKey)
            defaults.set(bodies.1, forKey: recentKey)
            return (glance, false)
        } catch {
            guard let latest = defaults.string(forKey: latestKey), let recent = defaults.string(forKey: recentKey),
                  let glance = try? Glance.of(latest: latest, recent: recent) else { return nil }
            return (glance, true)
        }
    }

    /// When the widgets ask again: every 15 minutes while the blue rate is published (weekdays,
    /// 7 to 20 h in Buenos Aires), hourly otherwise.
    static func nextRefresh(after date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Argentina/Buenos_Aires") ?? TimeZone(secondsFromGMT: -3 * 3600)!
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday
        let hour = calendar.component(.hour, from: date)
        let market = (2...6).contains(weekday) && (7..<20).contains(hour)
        return date.addingTimeInterval(market ? 15 * 60 : 60 * 60)
    }
}

enum GlanceColor {
    static let background = Color(red: 0x06 / 255, green: 0x13 / 255, blue: 0x25 / 255)
    static let text = Color(red: 0xF4 / 255, green: 0xF8 / 255, blue: 0xFC / 255)
    static let dim = Color(red: 0x93 / 255, green: 0xA9 / 255, blue: 0xC2 / 255)
    static let brand = Color(red: 0x7D / 255, green: 0xBE / 255, blue: 0xFF / 255)
    static let up = Color(red: 0x2F / 255, green: 0xD6 / 255, blue: 0x7B / 255)
    static let down = Color(red: 0xFF / 255, green: 0x5D / 255, blue: 0x5D / 255)

    static func of(_ move: Move?) -> Color {
        switch move?.direction {
        case .up: return up
        case .down: return down
        default: return dim
        }
    }
}

/// `▲ +0,6 %`, `▼ −1,2 %`, `= 0,0 %`; empty without a previous close.
func moveText(_ move: Move?, _ locale: AppLocale) -> String {
    guard let move else { return "" }
    let arrow: String
    switch move.direction {
    case .up: arrow = "▲"
    case .down: arrow = "▼"
    case .flat: arrow = "="
    }
    return "\(arrow) \(formatSignedPercent(move.ratio, locale))"
}

/// `1.710` / `1,710`: the sell price in whole pesos, for the smallest spaces.
func compactPrice(_ hundredths: Int, _ locale: AppLocale) -> String {
    formatInteger((hundredths + 50) / 100, locale)
}

/// A line through `values` (oldest first), scaled to the frame, with a soft fill under it.
struct Sparkline: View {
    let values: [Int]
    var color: Color = GlanceColor.brand
    var fill = true

    var body: some View {
        GeometryReader { geometry in
            if values.count > 1, let low = values.min(), let high = values.max() {
                let size = geometry.size
                let span = Double(max(high - low, 1))
                let points = values.enumerated().map { index, value in
                    CGPoint(x: size.width * Double(index) / Double(values.count - 1),
                            y: size.height * (1 - Double(value - low) / span) * 0.9 + size.height * 0.05)
                }
                ZStack {
                    if fill {
                        Path { path in
                            path.move(to: CGPoint(x: points[0].x, y: size.height))
                            points.forEach { path.addLine(to: $0) }
                            path.addLine(to: CGPoint(x: points[points.count - 1].x, y: size.height))
                            path.closeSubpath()
                        }
                        .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    }
                    Path { path in
                        path.move(to: points[0])
                        points.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
