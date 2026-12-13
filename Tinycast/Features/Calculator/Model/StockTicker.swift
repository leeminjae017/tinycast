import Foundation

struct StockQuery: Equatable, Hashable, Sendable {
    let symbol: String
    let quantity: Double
    let koreanDisplayName: String?
}

struct StockQuote: Equatable, Hashable, Sendable {
    let symbol: String
    let name: String
    let price: Double
    let previousClose: Double?
    let currency: String
    let exchange: String?
    let quantity: Double

    var totalPrice: Double { price * quantity }

    var change: Double? {
        guard let previousClose, previousClose > 0 else { return nil }
        return price - previousClose
    }

    var changePercent: Double? {
        guard let previousClose, previousClose > 0 else { return nil }
        return ((price - previousClose) / previousClose) * 100
    }

    var displaySymbol: String {
        quantity == 1 ? symbol : "\(CalcFormatter.display(quantity)) × \(symbol)"
    }

    var formattedPrice: String {
        let value = totalPrice
        if currency == "KRW" || currency == "JPY" {
            let rounded = value.rounded()
            let formatted = CalcFormatter.display(rounded)
            return currency == "KRW" ? "₩\(formatted)" : "¥\(formatted)"
        }
        let formatted = String(format: "%.2f", value)
        switch currency {
        case "USD": return "$\(formatted)"
        case "EUR": return "€\(formatted)"
        case "GBP": return "£\(formatted)"
        default: return "\(formatted) \(currency)"
        }
    }

    var formattedChangePercent: String? {
        guard let pct = changePercent else { return nil }
        let arrow = pct >= 0 ? "▲" : "▼"
        return String(format: "%@ %+.2f%%", arrow, pct)
    }

    var copyText: String {
        if currency == "KRW" || currency == "JPY" {
            return String(Int(totalPrice.rounded()))
        }
        return String(format: "%.2f", totalPrice)
    }

    var yahooURL: URL? {
        let encoded = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? symbol
        return URL(string: "https://finance.yahoo.com/quote/\(encoded)")
    }
}

enum StockTickerParser {
    private static let koreanAliases: [String: (symbol: String, name: String)] = [
        "삼성전자": ("005930.KS", "삼성전자"),
        "삼전": ("005930.KS", "삼성전자"),
        "삼성전자우": ("005935.KS", "삼성전자우"),
        "sk하이닉스": ("000660.KS", "SK하이닉스"),
        "하이닉스": ("000660.KS", "SK하이닉스"),
        "하닉": ("000660.KS", "SK하이닉스"),
        "네이버": ("035420.KS", "NAVER"),
        "naver": ("035420.KS", "NAVER"),
        "카카오": ("035720.KS", "카카오"),
        "현대차": ("005380.KS", "현대차"),
        "현대자동차": ("005380.KS", "현대차"),
        "기아": ("000270.KS", "기아"),
        "셀트리온": ("068270.KS", "셀트리온"),
        "lg에너지솔루션": ("373220.KS", "LG에너지솔루션"),
        "엘엔솔": ("373220.KS", "LG에너지솔루션"),
        "삼성바이오로직스": ("207940.KS", "삼성바이오로직스"),
        "삼성바이오": ("207940.KS", "삼성바이오로직스"),
        "삼바": ("207940.KS", "삼성바이오로직스"),
        "한화에어로스페이스": ("012450.KS", "한화에어로스페이스"),
        "한화에어로": ("012450.KS", "한화에어로스페이스"),
        "kb금융": ("105560.KS", "KB금융"),
        "신한지주": ("055550.KS", "신한지주"),
        "포스코": ("005490.KS", "POSCO홀딩스"),
        "posco": ("005490.KS", "POSCO홀딩스"),
        "두산에너빌리티": ("034020.KS", "두산에너빌리티"),
        "알테오젠": ("196170.KQ", "알테오젠"),
        "에코프로": ("086520.KQ", "에코프로"),
        "에코프로비엠": ("247540.KQ", "에코프로비엠"),
        "코스피": ("^KS11", "코스피"),
        "kospi": ("^KS11", "코스피"),
        "코스닥": ("^KQ11", "코스닥"),
        "kosdaq": ("^KQ11", "코스닥"),
        "나스닥": ("^IXIC", "나스닥"),
        "nasdaq": ("^IXIC", "나스닥"),
        "s&p500": ("^GSPC", "S&P 500"),
        "sp500": ("^GSPC", "S&P 500"),
        "다우": ("^DJI", "다우존스")
    ]

    /// Common short English words that are not intended as stock lookups when typed bare.
    private static let ignoredWords: Set<String> = [
        "a", "an", "and", "app", "apps", "are", "as", "at", "be", "by", "can", "cat", "chat",
        "clip", "copy", "date", "day", "do", "doc", "docs", "edit", "file", "files", "find",
        "for", "from", "get", "go", "has", "have", "help", "hide", "home", "how", "i", "if",
        "in", "is", "it", "join", "key", "lock", "log", "mac", "mail", "map", "maps", "math",
        "menu", "mute", "my", "new", "no", "not", "note", "notes", "now", "of", "off", "ok",
        "on", "one", "open", "or", "out", "page", "paste", "pdf", "pin", "play", "quit", "run",
        "save", "set", "show", "size", "skip", "sleep", "stop", "sum", "sync", "tab", "test",
        "text", "the", "this", "time", "tip", "tips", "to", "todo", "top", "try", "turn",
        "type", "undo", "unit", "up", "url", "use", "user", "view", "web", "what", "who",
        "why", "wifi", "win", "with", "word", "work", "yes", "you", "zoom"
    ]

    static func parse(_ raw: String) -> StockQuery? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32 else { return nil }

        var quantity = 1.0
        var token = trimmed
        let parts = trimmed.split(whereSeparator: \.isWhitespace)
        if parts.count == 2, let qty = Double(parts[0]), qty > 0, qty.isFinite {
            quantity = qty
            token = String(parts[1])
        } else if parts.count > 1 {
            return nil
        }

        let explicitDollar = token.hasPrefix("$")
        if explicitDollar {
            token = String(token.dropFirst())
        }
        guard !token.isEmpty else { return nil }

        let lower = token.lowercased()
        if let mapped = koreanAliases[lower] {
            return StockQuery(symbol: mapped.symbol, quantity: quantity, koreanDisplayName: mapped.name)
        }

        // Skip currency/unit keywords so calculator owns `usd`, `btc`, `kg`, `km`, etc.
        if !explicitDollar {
            if CalcCurrency.byName[lower] != nil || CalcUnits.byName[lower] != nil {
                return nil
            }
            if quantity == 1, ignoredWords.contains(lower) {
                return nil
            }
        }

        // 6-digit Korean stock code (e.g. `005930` -> `005930.KS`)
        if token.count == 6, token.allSatisfy(\.isNumber) {
            return StockQuery(symbol: "\(token).KS", quantity: quantity, koreanDisplayName: nil)
        }

        // US / global ticker: 1-5 ASCII letters (e.g., `AAPL`, `aapl`, `MU`, `mu`, `SNDK`, `BRK.B`)
        let upper = token.uppercased()
        if isTickerFormat(upper) {
            return StockQuery(symbol: upper, quantity: quantity, koreanDisplayName: nil)
        }
        return nil
    }

    private static func isTickerFormat(_ text: String) -> Bool {
        if let dot = text.firstIndex(of: ".") {
            let base = text[..<dot]
            let suffix = text[text.index(after: dot)...]
            return (1...5).contains(base.count) && base.allSatisfy(\.isASCIIUpperLetter)
                && (1...2).contains(suffix.count) && suffix.allSatisfy(\.isASCIIUpperLetter)
        }
        return (1...5).contains(text.count) && text.allSatisfy(\.isASCIIUpperLetter)
    }
}

private extension Character {
    var isASCIIUpperLetter: Bool {
        guard let ascii = asciiValue else { return false }
        return ascii >= 65 && ascii <= 90
    }
}

enum StockQuoteParser {
    private struct ChartResponse: Decodable {
        struct Chart: Decodable {
            struct Result: Decodable {
                struct Meta: Decodable {
                    let symbol: String?
                    let shortName: String?
                    let longName: String?
                    let regularMarketPrice: Double?
                    let chartPreviousClose: Double?
                    let previousClose: Double?
                    let currency: String?
                    let fullExchangeName: String?
                    let exchangeName: String?
                }
                let meta: Meta
            }
            let result: [Result]?
        }
        let chart: Chart
    }

    static func decode(data: Data, query: StockQuery) -> StockQuote? {
        guard let decoded = try? JSONDecoder().decode(ChartResponse.self, from: data),
            let meta = decoded.chart.result?.first?.meta,
            let price = meta.regularMarketPrice, price > 0, price.isFinite
        else { return nil }
        let name = query.koreanDisplayName ?? meta.shortName ?? meta.longName ?? query.symbol
        return StockQuote(
            symbol: meta.symbol ?? query.symbol,
            name: name,
            price: price,
            previousClose: meta.chartPreviousClose ?? meta.previousClose,
            currency: meta.currency ?? "USD",
            exchange: meta.fullExchangeName ?? meta.exchangeName,
            quantity: query.quantity
        )
    }
}
