import Foundation
import Observation

/// Fetches live stock quotes on demand via an ephemeral session with debounce and short caching.
@MainActor
@Observable
final class StockQuoteStore {
    private struct Cached {
        let quote: StockQuote?
        let fetchedAt: Date
    }

    private static let cacheTTL: TimeInterval = 60
    private static let debounceNanoseconds: UInt64 = 250_000_000

    private(set) var revision = 0
    @ObservationIgnored private var cache: [String: Cached] = [:]
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    @ObservationIgnored private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 6
        return URLSession(configuration: config)
    }()

    func lookup(query: String) {
        fetchTask?.cancel()
        guard let parsed = StockTickerParser.parse(query) else { return }
        if let entry = cache[parsed.symbol], Date().timeIntervalSince(entry.fetchedAt) < Self.cacheTTL {
            return
        }
        fetchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.debounceNanoseconds)
            guard !Task.isCancelled, let self else { return }
            await self.fetch(parsed)
        }
    }

    func quote(for query: String) -> StockQuote? {
        _ = revision
        guard let parsed = StockTickerParser.parse(query),
            let entry = cache[parsed.symbol],
            Date().timeIntervalSince(entry.fetchedAt) < Self.cacheTTL,
            let cached = entry.quote
        else { return nil }
        return StockQuote(
            symbol: cached.symbol,
            name: parsed.koreanDisplayName ?? cached.name,
            price: cached.price,
            previousClose: cached.previousClose,
            currency: cached.currency,
            exchange: cached.exchange,
            quantity: parsed.quantity
        )
    }

    private func fetch(_ query: StockQuery) async {
        guard let encoded = query.symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?interval=1d&range=1d")
        else { return }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard !Task.isCancelled else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let decoded = status == 200 ? StockQuoteParser.decode(data: data, query: query) : nil
            cache[query.symbol] = Cached(quote: decoded, fetchedAt: Date())
            revision &+= 1
        } catch {
            // Network errors stay silent so the launcher never flashes an error card while typing.
        }
    }
}
