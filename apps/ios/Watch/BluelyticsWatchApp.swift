// The Apple Watch app: one page per rate (scroll the Digital Crown), all with the same view; a tap or
// a sideways swipe changes the price shown large (sell, buy, average), and the button in the corner
// opens a dollars-to-pesos converter driven by the crown. It fetches on its own, over the watch's
// Wi-Fi or cellular, so it works without the iPhone nearby.
import BluelyticsCore
import SwiftUI
import WatchKit
import WidgetKit
import os

/// A few lines in the system log (launch, data, pages), which tool/ci.sh prints with the screenshots.
private let log = Logger(subsystem: "com.bluelytics.mobile.watch", category: "app")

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

    private var loadedAt: Date?

    /// Asked for at launch and every time the app comes to the front, which at launch is twice in
    /// a moment: a load that just succeeded is not repeated unless `force`.
    func refresh(force: Bool = false) async {
        guard !loading else { return }
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 30 { return }
        loading = true
        if let loaded = await GlanceLoader.load() {
            glance = loaded.glance
            stale = loaded.stale
            failed = false
            loadedAt = loaded.stale ? nil : Date()
            log.notice("rates loaded, stale \(loaded.stale, privacy: .public)")
            // The complications read the same feeds: let them catch up now.
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            failed = glance == nil
            log.notice("rates did not load")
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
                Button(glanceLocale == .es ? "Reintentar" : "Retry") { Task { await model.refresh(force: true) } }
            }
        } else {
            ProgressView { Text(verbatim: Strings.of(glanceLocale).loading) }
        }
    }
}

/// For the screenshots (tool/ci.sh): `-startPage oficial` opens on that rate, `-startPage converter`
/// on the converter, and `-side buy` sets the price. Launch arguments are read as defaults.
private let startPage = UserDefaults.standard.string(forKey: "startPage")

/// What the pages can push.
private enum Route: Hashable {
    case converter
}

private struct Pages: View {
    let glance: Glance
    let stale: Bool
    @State private var page: Rate = startPage.flatMap(Rate.init(rawValue:)) ?? .blue
    @State private var path: [Route] = startPage == "converter" ? [.converter] : []
    /// The price shown large, remembered.
    @AppStorage("side") private var sideName = Side.sell.rawValue

    var body: some View {
        let side = Side(rawValue: sideName) ?? .sell
        NavigationStack(path: $path) {
            TabView(selection: $page) {
                ForEach(glance.latest.rates, id: \.self) { rate in
                    QuotePage(rate: rate, glance: glance, stale: stale, side: side,
                              onSide: { sideName = $0.rawValue }, onConvert: { if path.isEmpty { path.append(.converter) } })
                        .tag(rate)
                }
            }
            .tabViewStyle(.verticalPage)
            .navigationDestination(for: Route.self) { _ in
                if let blue = glance.latest.blue {
                    ConverterView(blue: blue, oficial: glance.latest.oficial)
                }
            }
            .onAppear { log.notice("pages on screen, start page \(startPage ?? "-", privacy: .public)") }
        }
    }
}

/// One rate: the chosen price large, its move against the previous close and the last weeks as a
/// line (the dollars; the euros have no daily series), and the other price underneath.
private struct QuotePage: View {
    let rate: Rate
    let glance: Glance
    let stale: Bool
    let side: Side
    let onSide: (Side) -> Void
    let onConvert: () -> Void

    private var locale: AppLocale { glanceLocale }
    private var strings: Strings { Strings.of(locale) }

    var body: some View {
        let move = glance.snapshot.move(rate, side)
        let spark = glance.spark(rate, side)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(verbatim: strings.sideName(side).uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(GlanceColor.dim)
                // Three prices to tap through.
                HStack(spacing: 3) {
                    ForEach(Side.allCases, id: \.self) { value in
                        Circle()
                            .fill(value == side ? GlanceColor.brand : GlanceColor.dim.opacity(0.45))
                            .frame(width: 4, height: 4)
                    }
                }
                .accessibilityHidden(true)
            }
            if let quote = glance.latest.quote(rate) {
                Text(verbatim: formatPesos(quote.value(side), locale))
                    .font(.system(size: 30, weight: .bold).monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    // The trend line gives way before the price shrinks.
                    .layoutPriority(1)
                if let move {
                    Text(verbatim: "\(moveText(move, locale))  \(formatSignedAmount(move.delta, locale))")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(GlanceColor.of(move))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                if spark.count > 1 {
                    // Gives way first on the small watches.
                    Sparkline(values: spark).frame(minHeight: 8, maxHeight: 28).padding(.vertical, 2)
                }
                other(quote)
                if rate == .blue, let gap = glance.snapshot.gap {
                    Text(verbatim: "\(strings.gap) \(formatPercent(gap, locale))")
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(GlanceColor.dim)
                }
            }
            if let updated = glance.latest.updatedAt {
                Text(verbatim: "\(stale ? "⚠︎ " : "")\(strings.updated) \(formatTime(updated))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(stale ? GlanceColor.down : GlanceColor.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { change(side.next) }
        // Sideways only: up and down belongs to the pages.
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            let across = drag.translation.width, along = drag.translation.height
            guard abs(across) > abs(along) * 1.5 else { return }
            change(across < 0 ? side.next : side.previous)
        })
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: locale == .es ? "Tocá para cambiar entre venta, compra y promedio" : "Tap to switch between sell, buy and average"))
        .navigationTitle(strings.rateName(rate))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onConvert) {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .accessibilityLabel(Text(verbatim: strings.calcTitle))
            }
        }
        .containerBackground(GlanceColor.background.gradient, for: .tabView)
    }

    private func change(_ value: Side) {
        WKInterfaceDevice.current().play(.click)
        onSide(value)
    }

    /// Under the large price: the buy price when sell is large, sell when buy is, both for the average.
    private func other(_ quote: Quote) -> some View {
        let label: String
        let value: String
        switch side {
        case .sell:
            label = strings.buy
            value = formatPesos(quote.buy, locale)
        case .buy:
            label = strings.sell
            value = formatPesos(quote.sell, locale)
        case .average:
            label = "\(strings.buy) / \(strings.sell)"
            value = "\(formatAmount(quote.buy, locale)) / \(formatAmount(quote.sell, locale))"
        }
        return HStack(spacing: 6) {
            Text(verbatim: label)
            Spacer(minLength: 0)
            Text(verbatim: value).monospacedDigit()
        }
        .font(.system(size: 13))
        .foregroundStyle(GlanceColor.dim)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// Dollars to pesos at the blue rate (and the official one): the Digital Crown sets the amount.
private struct ConverterView: View {
    let blue: Quote
    let oficial: Quote?
    /// A position in `converterAmounts`, which the crown moves a step at a time.
    @State private var position = Double(converterStart)
    @FocusState private var focused: Bool

    private var locale: AppLocale { glanceLocale }
    private var strings: Strings { Strings.of(locale) }

    var body: some View {
        let amount = converterAmount(at: position)
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "US$" + (locale == .es ? nbsp : "") + formatInteger(amount, locale))
                .font(.system(size: 30, weight: .bold).monospacedDigit())
                .foregroundStyle(GlanceColor.brand)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusable()
                .focused($focused)
                .digitalCrownRotation(
                    $position, from: 0, through: Double(converterAmounts.count - 1), by: 1,
                    sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true
                )
                .accessibilityValue(Text(verbatim: formatInteger(amount, locale)))
            row(strings.ifYouBuy, amount * blue.sell)
            row(strings.ifYouSell, amount * blue.buy)
            if let oficial {
                row(strings.oficialShort, amount * oficial.sell)
            }
            Text(verbatim: "\(strings.blue) · \(locale == .es ? "girá la corona" : "turn the crown")")
                .font(.system(size: 11))
                .foregroundStyle(GlanceColor.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(strings.calcTitle)
        .containerBackground(GlanceColor.background.gradient, for: .navigation)
        .onAppear {
            focused = true
            log.notice("converter on screen")
        }
    }

    private func row(_ label: String, _ pesos: Int) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: label).foregroundStyle(GlanceColor.dim)
            Spacer(minLength: 0)
            Text(verbatim: formatPesos(pesos, locale)).monospacedDigit().fontWeight(.semibold)
        }
        .font(.system(size: 14))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
