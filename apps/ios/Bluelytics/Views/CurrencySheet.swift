// The currency picker, for the calculator and for Today's second currency: search on top, then the
// main currencies, the Americas, and the rest.
import BluelyticsCore
import SwiftUI

struct CurrencySheet: View {
    let currencies: [CalcCurrency]
    let selected: String
    let strings: Strings
    let onPick: (String) -> Void
    let onClose: () -> Void
    @State private var query = ""

    private struct Entry: Identifiable {
        let id: String
        let header: String?
        let currency: CalcCurrency?
    }

    private var entries: [Entry] {
        var out: [Entry] = []
        var group: CurrencyGroup?
        for currency in currencies where matchesCurrency(currency, query) {
            if currency.group != group {
                group = currency.group
                let title: String
                switch currency.group {
                case .main: title = strings.groupMain
                case .americas: title = strings.groupAmericas
                case .other: title = strings.groupOther
                }
                out.append(Entry(id: "group-\(title)", header: title, currency: nil))
            }
            out.append(Entry(id: currency.code, header: nil, currency: currency))
        }
        return out
    }

    var body: some View {
        let rows = entries
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                styled(strings.chooseCurrency, BlType.h2())
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onClose) {
                    GlyphIcon(.close, size: 20, color: Bl.soft).padding(11)
                }
                .buttonStyle(Quiet())
                .accessibilityLabel(Text(verbatim: strings.close))
            }
            .padding(EdgeInsets(top: 18, leading: Bl.gutter, bottom: 8, trailing: 6))
            HStack(spacing: 10) {
                GlyphIcon(.search, size: 18, color: Bl.dim)
                TextField("", text: $query, prompt: Text(verbatim: strings.searchCurrency).foregroundColor(Bl.dim))
                    .textStyle(sans(16, height: 1.3))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .padding(.vertical, 14)
            }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 2).fill(Bl.ink.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Bl.lineStrong, lineWidth: 1))
            .padding(.horizontal, Bl.gutter)
            Spacer().frame(height: 6)
            if rows.isEmpty {
                styled(strings.noMatches, BlType.body(Bl.dim)).padding(Bl.gutter)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { entry in
                            if let header = entry.header {
                                styled(header.uppercased(), BlType.label(Bl.brandInk))
                                    .accessibilityAddTraits(.isHeader)
                                    .padding(EdgeInsets(top: 18, leading: Bl.gutter, bottom: 8, trailing: Bl.gutter))
                            } else if let currency = entry.currency {
                                row(currency)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Bl.surface.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func row(_ currency: CalcCurrency) -> some View {
        let active = currency.code == selected
        return Button { onPick(currency.code) } label: {
            HStack(spacing: 0) {
                // The flag, or an empty slot of the same width so the codes stay aligned.
                Text(verbatim: currencyFlag(currency.code) ?? "")
                    .font(.system(size: 18))
                    .frame(width: 32, alignment: .leading)
                    .accessibilityHidden(true)
                styled(currency.code, mono(13, weight: 600, color: active ? Bl.text : Bl.brandInk, tracking: 0.04, height: 1.2))
                    .frame(width: 52, alignment: .leading)
                styled(currency.name, sans(15.5, weight: active ? 600 : 400, color: active ? Bl.text : Bl.soft, height: 1.25))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if active { GlyphIcon(.check, size: 18, color: Bl.up) }
            }
            .padding(.horizontal, Bl.gutter)
            .padding(.vertical, 13)
            .background(active ? Bl.brand.opacity(0.16) : Color.clear)
            .overlay(alignment: .bottom) { Bl.line.frame(height: 1) }
        }
        .buttonStyle(Quiet(minHeight: 48))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(currency.name) (\(currency.code))"))
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}
