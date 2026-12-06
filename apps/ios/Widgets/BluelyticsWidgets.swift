// The blue-rate widget, built twice from this folder: in the iPhone app's widget extension (home
// screen and lock screen) and in the watch app's (complications and the Smart Stack).
import BluelyticsCore
import SwiftUI
import WidgetKit

struct RateEntry: TimelineEntry {
    let date: Date
    let glance: Glance?
    let stale: Bool
}

struct RateProvider: TimelineProvider {
    func placeholder(in context: Context) -> RateEntry {
        RateEntry(date: Date(), glance: .sample, stale: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (RateEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        Task { completion(await entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RateEntry>) -> Void) {
        Task {
            let entry = await entry()
            completion(Timeline(entries: [entry], policy: .after(GlanceLoader.nextRefresh(after: entry.date))))
        }
    }

    private func entry() async -> RateEntry {
        let loaded = await GlanceLoader.load()
        return RateEntry(date: Date(), glance: loaded?.glance, stale: loaded?.stale ?? false)
    }
}

@main
struct BluelyticsWidgets: WidgetBundle {
    var body: some Widget {
        BlueRateWidget()
    }
}

struct BlueRateWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(watchOS)
        return [.accessoryRectangular, .accessoryCircular, .accessoryInline, .accessoryCorner]
        #else
        return [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        #endif
    }

    var body: some WidgetConfiguration {
        let strings = Strings.of(glanceLocale)
        return StaticConfiguration(kind: "BlueRate", provider: RateProvider()) { entry in
            RateWidgetView(entry: entry)
        }
        .configurationDisplayName(strings.blue)
        .description(glanceLocale == .es ? "El dólar blue y el oficial, con la variación del día." : "The blue and official dollar, with the day's change.")
        .supportedFamilies(families)
    }
}

struct RateWidgetView: View {
    let entry: RateEntry
    @Environment(\.widgetFamily) private var family

    private var locale: AppLocale { glanceLocale }
    private var strings: Strings { Strings.of(locale) }

    var body: some View {
        Group {
            if let glance = entry.glance, let blue = glance.latest.blue {
                content(glance, blue)
            } else {
                Text(verbatim: locale == .es ? "Sin datos" : "No data")
                    .font(.caption)
                    .foregroundStyle(GlanceColor.dim)
            }
        }
        .widgetBackground(GlanceColor.background)
    }

    @ViewBuilder
    private func content(_ glance: Glance, _ blue: Quote) -> some View {
        let move = glance.snapshot.blueMove
        switch family {
        case .accessoryInline:
            Text(verbatim: "Blue \(formatPesos(blue.sell, locale)) \(moveText(move, locale))")
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text(verbatim: "BLUE").font(.system(size: 9, weight: .semibold))
                Text(verbatim: compactPrice(blue.sell, locale))
                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                    .minimumScaleFactor(0.6)
                if let move { Text(verbatim: move.direction == .up ? "▲" : move.direction == .down ? "▼" : "=").font(.system(size: 9)) }
            }
            .widgetAccentable()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: strings.blue.uppercased()).font(.system(size: 11, weight: .semibold)).widgetAccentable()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: formatPesos(blue.sell, locale)).font(.system(size: 20, weight: .bold).monospacedDigit())
                    Text(verbatim: moveText(move, locale)).font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
                if let oficial = glance.latest.oficial {
                    Text(verbatim: "\(locale == .es ? "Oficial" : "Official") \(formatPesos(oficial.sell, locale))")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        #if os(watchOS)
        case .accessoryCorner:
            Text(verbatim: compactPrice(blue.sell, locale))
                .font(.system(size: 18, weight: .bold).monospacedDigit())
                .widgetLabel { Text(verbatim: "Blue \(moveText(move, locale))") }
        #endif
        case .systemMedium:
            medium(glance, blue)
        default:
            small(glance, blue)
        }
    }

    private func small(_ glance: Glance, _ blue: Quote) -> some View {
        let move = glance.snapshot.blueMove
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: strings.blue.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(GlanceColor.dim)
            Text(verbatim: formatPesos(blue.sell, locale))
                .font(.system(size: 30, weight: .bold).monospacedDigit())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .foregroundStyle(GlanceColor.text)
            Text(verbatim: moveText(move, locale))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(GlanceColor.of(move))
            Sparkline(values: glance.spark, color: GlanceColor.brand)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 4)
            footer(glance)
        }
    }

    private func medium(_ glance: Glance, _ blue: Quote) -> some View {
        HStack(alignment: .top, spacing: 14) {
            small(glance, blue)
            VStack(alignment: .leading, spacing: 8) {
                if let oficial = glance.latest.oficial {
                    tile(strings.oficial, formatPesos(oficial.sell, locale), moveText(glance.snapshot.oficialMove, locale), GlanceColor.of(glance.snapshot.oficialMove))
                }
                if let gap = glance.snapshot.gap {
                    tile(strings.gap, formatPercent(gap, locale), "", GlanceColor.dim)
                }
                if let euro = glance.latest.blueEuro {
                    tile(strings.euroBlue, formatPesos(euro.sell, locale), "", GlanceColor.dim)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(_ label: String, _ value: String, _ note: String, _ noteColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.5).foregroundStyle(GlanceColor.dim)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: value).font(.system(size: 16, weight: .bold).monospacedDigit()).foregroundStyle(GlanceColor.text)
                if !note.isEmpty {
                    Text(verbatim: note).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(noteColor)
                }
            }
        }
    }

    private func footer(_ glance: Glance) -> some View {
        Group {
            if let updated = glance.latest.updatedAt {
                Text(verbatim: "\(entry.stale ? "⚠︎ " : "")\(formatTime(updated))")
            } else {
                Text(verbatim: "")
            }
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(GlanceColor.dim)
    }
}

extension View {
    /// The widget's background: `containerBackground` where it exists (iOS 17, watchOS 10), a plain
    /// background on iOS 16.
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, watchOS 10.0, *) {
            containerBackground(color, for: .widget)
        } else {
            background(color)
        }
    }
}
