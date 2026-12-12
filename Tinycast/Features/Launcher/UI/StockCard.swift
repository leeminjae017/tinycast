import SwiftUI

struct StockCard: View {
    @Environment(\.metrics) private var metrics
    let quote: StockQuote
    let krwRate: Double?
    let selected: Bool
    let onTap: () -> Void

    private var leftBadge: String {
        if let exchange = quote.exchange, !exchange.isEmpty {
            return "\(quote.name) · \(exchange)"
        }
        return quote.name
    }

    private var rightBadge: String? {
        var parts: [String] = []
        if let pct = quote.formattedChangePercent {
            parts.append(pct)
        }
        if quote.currency != "KRW", let krwRate {
            let krw = (quote.totalPrice * krwRate).rounded()
            parts.append("₩\(CalcFormatter.display(krw))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var changeColor: Color {
        guard let change = quote.change else { return .secondary }
        return change >= 0 ? .green : .red
    }

    var body: some View {
        HStack(spacing: 0) {
            LeadCardColumn(
                text: AttributedString(quote.displaySymbol),
                badge: leftBadge,
                weight: .semibold)
            Image(systemName: "arrow.right")
                .font(metrics.typography.calcArrow)
                .foregroundStyle(.tertiary)
            VStack(spacing: metrics.spacing.md) {
                Text(quote.formattedPrice)
                    .font(metrics.typography.calcResult.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let rightBadge {
                    Text(rightBadge)
                        .font(metrics.typography.keyCap)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(changeColor)
                        .padding(.horizontal, metrics.spacing.sm)
                        .padding(.vertical, metrics.spacing.xxs)
                        .background(
                            RoundedRectangle(cornerRadius: metrics.radius.keyCap, style: .continuous)
                                .fill(Theme.Colors.controlSurface)
                        )
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, metrics.spacing.md)
        }
        .padding(.vertical, metrics.spacing.xl)
        .frame(maxWidth: .infinity)
        .leadCard(selected: selected)
        .contentShape(RoundedRectangle(cornerRadius: metrics.radius.card, style: .continuous))
        .onTapGesture(perform: onTap)
    }
}
