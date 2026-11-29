// The Apple Watch app: the blue dollar, the official dollar and the euro, one page each (scroll the
// Digital Crown). It fetches on its own, over the watch's Wi-Fi or cellular, so it works without the
// iPhone nearby.
import BluelyticsCore
import SwiftUI
import WidgetKit

@main
struct BluelyticsWatchApp: App {
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environmentObject(model)
                .task { await model.refresh() }
                .onChange(of: phase) { _, now in
                    if now == .active { Task { await model.refresh() } }
                }
        }
    }
}

@MainActor
final class WatchModel: ObservableObject {
    @Published private(set) var glance: Glance?
    @Published private(set) var stale = false
    @Published private(set) var loading = false
    @Published private(set) var failed = false

    func refresh() async {
        guard !loading else { return }
        loading = true
        if let loaded = await GlanceLoader.load() {
            glance = loaded.glance
            stale = loaded.stale
            failed = false
            // The complications read the same feeds: let them catch up now.
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            failed = glance == nil
        }
        loading = false
    }
}

struct WatchRoot: View {
    @EnvironmentObject private var model: WatchModel

    var body: some View {
        if let glance = model.glance {
            Pages(glance: glance, stale: model.stale)
        } else if model.failed {
            VStack(spacing: 10) {
                Text(verbatim: glanceLocale == .es ? "Sin conexión" : "No connection")
                    .font(.headline)
                Button(glanceLocale == .es ? "Reintentar" : "Retry") { Task { await model.refresh() } }
            }
        } else {
            ProgressView()
        }
    }
}

private struct Pages: View {
    let glance: Glance
    let stale: Bool

    private var locale: AppLocale { glanceLocale }
    private var strings: Strings { Strings.of(locale) }

    var body: some View {
        NavigationStack {
            pages
        }
    }

    private var pages: some View {
        TabView {
            if let blue = glance.latest.blue {
                QuotePage(title: strings.blue, quote: blue, move: glance.snapshot.blueMove, spark: glance.spark,
                          note: glance.snapshot.gap.map { "\(strings.gap) \(formatPercent($0, locale))" },
                          updated: glance.latest.updatedAt, stale: stale)
            }
            if let oficial = glance.latest.oficial {
                QuotePage(title: strings.oficial, quote: oficial, move: glance.snapshot.oficialMove, spark: [],
                          note: nil, updated: glance.latest.updatedAt, stale: stale)
            }
            if let euro = glance.latest.blueEuro {
                QuotePage(title: strings.euroBlue, quote: euro, move: nil, spark: [],
                          note: glance.latest.oficialEuro.map { "\(strings.euroOficial) \(formatPesos($0.sell, locale))" },
                          updated: glance.latest.updatedAt, stale: stale)
            }
        }
        .tabViewStyle(.verticalPage)
    }
}

private struct QuotePage: View {
    let title: String
    let quote: Quote
    let move: Move?
    let spark: [Int]
    let note: String?
    let updated: Date?
    let stale: Bool

    private var locale: AppLocale { glanceLocale }
    private var strings: Strings { Strings.of(locale) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: strings.sell.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(GlanceColor.dim)
            Text(verbatim: formatPesos(quote.sell, locale))
                .font(.system(size: 34, weight: .bold).monospacedDigit())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if move != nil {
                Text(verbatim: "\(moveText(move, locale))  \(formatSignedAmount(move!.delta, locale))")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(GlanceColor.of(move))
            }
            if spark.count > 1 {
                Sparkline(values: spark).frame(height: 28).padding(.vertical, 2)
            }
            HStack {
                Text(verbatim: strings.buy)
                Spacer()
                Text(verbatim: formatPesos(quote.buy, locale)).monospacedDigit()
            }
            .font(.system(size: 13))
            .foregroundStyle(GlanceColor.dim)
            if let note {
                Text(verbatim: note)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(GlanceColor.dim)
            }
            if let updated {
                Text(verbatim: "\(stale ? "⚠︎ " : "")\(strings.updated) \(formatTime(updated))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(stale ? GlanceColor.down : GlanceColor.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .navigationTitle(title)
        .containerBackground(GlanceColor.background.gradient, for: .tabView)
    }
}
