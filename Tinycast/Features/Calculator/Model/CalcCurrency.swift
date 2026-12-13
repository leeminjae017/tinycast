import Foundation

/// One currency: the ISO 4217 code shown by the amount, plus the long label used as a card badge.
struct CurrencyDef: Equatable, Sendable {
    let code: String
    let name: String

    var localizedName: String {
        Locale.current.localizedString(forCurrencyCode: code) ?? name
    }
}

/// A rate snapshot in units per 1 `base`. `CurrencyRateStore` fetches; the engine never does.
struct CurrencyRates: Codable, Equatable, Sendable {
    let base: String
    let rates: [String: Double]
    /// When this was downloaded: drives staleness, and doubles as the memo key in `CalcMemo`.
    let fetchedAt: Date

    func rate(for code: String) -> Double? {
        if code == CalcCurrency.satoshi.code {
            return rate(for: "BTC").map { $0 * CalcCurrency.satoshisPerBitcoin }
        }
        if let rate = rates[code], rate > 0, rate.isFinite { return rate }
        return code == base ? 1 : nil
    }

    /// Cross-rate through the base currency.
    func convert(_ amount: Double, from: String, to: String) -> Double? {
        guard let source = rate(for: from), let target = rate(for: to) else { return nil }
        let output = amount / source * target
        return output.isFinite ? output : nil
    }
}

enum CalcCurrency {
    enum ConversionParse: Equatable {
        case value(input: Double, from: CurrencyDef, to: CurrencyDef, output: Double)
        /// One side is a currency, the other a measurement unit — `10 usd to kg`.
        case mismatch(from: String, to: String)
        /// Both sides are currencies but the snapshot doesn't quote one of them.
        case noRate(code: String)
        /// No snapshot has ever been downloaded (first run, still offline).
        case unavailable
    }

    static let categoryName = String(localized: "Currency")

    /// `expr currency [to|in|->] currency`, shaped like `CalcUnits.parseConversion`, run after it.
    static func parseConversion(_ tokens: [CalcToken], rates: CurrencyRates?) -> ConversionParse? {
        let tokens = amountFirst(tokens)
        guard tokens.count >= 3, CalcUnits.isConnector(tokens[tokens.count - 2]) else {
            return parsePair(tokens, rates: rates)
        }
        guard case .ident(let toName) = tokens[tokens.count - 1],
            case .ident(let fromName) = tokens[tokens.count - 3]
        else { return nil }

        // A side that is neither currency nor unit is just a typo, and gets no card.
        switch (byName[fromName], byName[toName]) {
        case (nil, nil):
            return nil
        case (.some, nil):
            guard let to = CalcUnits.byName[toName] else { return nil }
            return .mismatch(from: categoryName, to: to.category.displayName)
        case (nil, .some):
            guard let from = CalcUnits.byName[fromName] else { return nil }
            return .mismatch(from: from.category.displayName, to: categoryName)
        case (let from?, let to?):
            return convert(Array(tokens[0..<(tokens.count - 3)]), from: from, to: to, rates: rates)
        }
    }

    /// Without a snapshot only a currency pair parses to `.unavailable`, whatever its amount.
    static func isPair(_ tokens: [CalcToken]) -> Bool {
        guard case .unavailable? = parseConversion(tokens, rates: nil) else { return false }
        return true
    }

    /// Money is written sign-first (`€20`), so swap it back into the `amount currency` order.
    private static func amountFirst(_ tokens: [CalcToken]) -> [CalcToken] {
        guard tokens.count >= 2, case .ident(let name) = tokens[0], byName[name] != nil,
            numberToken(tokens[1])
        else { return tokens }
        var reordered = tokens
        reordered.swapAt(0, 1)
        return reordered
    }

    private static func convert(
        _ valueTokens: [CalcToken], from: CurrencyDef, to: CurrencyDef, rates: CurrencyRates?
    ) -> ConversionParse? {
        let input: Double
        if valueTokens.isEmpty {
            input = 1
        } else if let value = CalcExpressionParser.scalar(valueTokens) {
            input = value
        } else {
            return nil
        }

        guard let rates else { return .unavailable }
        guard rates.rate(for: from.code) != nil else { return .noRate(code: from.code) }
        guard rates.rate(for: to.code) != nil else { return .noRate(code: to.code) }
        guard let output = rates.convert(input, from: from.code, to: to.code) else {
            return .noRate(code: to.code)
        }
        return .value(input: input, from: from, to: to, output: output)
    }

    private static func numberToken(_ token: CalcToken) -> Bool {
        switch token {
        case .number, .compactNumber:
            return true
        default:
            return false
        }
    }

    /// `100 usd nzd`: the amount is required, as codes double as words and `try all` is a search.
    private static func parsePair(_ tokens: [CalcToken], rates: CurrencyRates?) -> ConversionParse? {
        let valueTokens = tokens.dropLast(2)
        guard !valueTokens.isEmpty,
            case .ident(let fromName) = tokens[tokens.count - 2], let from = byName[fromName],
            case .ident(let toName) = tokens[tokens.count - 1], let to = byName[toName]
        else { return nil }
        return convert(Array(valueTokens), from: from, to: to, rates: rates)
    }

    /// Hand-written because CLDR won't assign a shared noun. docs/features/calculator.md
    private static let contested: [String: [String]] = [
        "USD": ["dollar", "dollars"],
        "CHF": ["franc", "francs"],
        "GBP": ["pound", "pounds"],
        "MXN": ["peso", "pesos"],
        "INR": ["rupee", "rupees"],
        "KES": ["shilling", "shillings"],
        "AED": ["dirham", "dirhams"],
        "KRW": ["won"],
        "RON": ["leu", "lei"],
        "RUB": ["ruble", "rubles"],
        "SAR": ["riyal", "riyals"]
    ]

    /// ISO 4217's own names where CLDR differs; the standard is the source of truth.
    private static let isoNames: [String: [String]] = [
        "CNY": ["rmb", "renminbi"]  // ISO 4217 names CNY "Yuan Renminbi"; CLDR says "Chinese Yuan"
    ]

    /// Codes daily use spells from CLDR's sign, not ISO 4217. docs/features/calculator.md
    private static let signCodes: [String: [String]] = [
        "TWD": ["ntd"]  // CLDR writes TWD "NT$", so Taiwan types the sign's code, not TWD
    ]

    /// Hand-written because no standards body names a coin. docs/features/calculator.md
    static let crypto: [(code: String, name: String, aliases: [String])] = [
        ("ADA", "Cardano", ["cardano"]),
        ("AVAX", "Avalanche", ["avalanche"]),
        ("BCH", "Bitcoin Cash", []),
        ("BNB", "BNB", ["binance"]),
        ("BSV", "Bitcoin SV", []),
        ("BTC", "Bitcoin", ["bitcoin"]),
        ("DASH", "Dash", []),
        ("DOGE", "Dogecoin", ["dogecoin"]),
        ("DOT", "Polkadot", ["polkadot"]),
        ("EOS", "EOS", []),
        ("ETC", "Ethereum Classic", []),
        ("ETH", "Ethereum", ["ethereum", "ether"]),
        ("LTC", "Litecoin", ["litecoin"]),
        ("LUNA", "Terra", ["terra"]),
        ("NEO", "Neo", []),
        ("POL", "Polygon", ["polygon"]),
        ("SHIB", "Shiba Inu", ["shiba"]),
        ("SOL", "Solana", ["solana"]),
        ("TRX", "TRON", ["tron"]),
        ("USDT", "Tether", ["tether"]),
        ("XLM", "Stellar", ["stellar"]),
        ("XMR", "Monero", ["monero"]),
        ("XRP", "XRP", ["ripple"])
    ]

    /// `CurrencyRateStore` builds its request from this, so the two lists cannot drift apart.
    static let cryptoCodes: [String] = crypto.map(\.code)

    /// A fixed split of BTC, so it is priced off that rate and never fetched as a coin of its own.
    static let satoshi = CurrencyDef(code: "SATS", name: "Satoshi")
    static let satoshisPerBitcoin = 100_000_000.0

    /// Contested and colloquial Korean currency names so inputs like `100달러`, `399리라` resolve.
    private static let koreanContested: [String: [String]] = [
        "USD": ["달러", "불", "미국달러", "미달러"],
        "KRW": ["원", "한국원"],
        "EUR": ["유로"],
        "JPY": ["엔", "엔화", "일본엔"],
        "CNY": ["위안", "위안화", "중국위안"],
        "TRY": ["리라", "터키리라", "튀르키예리라"],
        "GBP": ["파운드", "영국파운드"],
        "CHF": ["프랑", "스위스프랑"],
        "MXN": ["페소", "멕시코페소"],
        "PHP": ["필리핀페소"],
        "INR": ["루피", "인도루피"],
        "RUB": ["루블", "러시아루블"],
        "AUD": ["호주달러"],
        "CAD": ["캐나다달러"],
        "HKD": ["홍콩달러"],
        "TWD": ["대만달러"],
        "SGD": ["싱가포르달러"],
        "NZD": ["뉴질랜드달러"],
        "SEK": ["크로나", "스웨덴크로나"],
        "NOK": ["크로네", "노르웨이크로네"],
        "DKK": ["덴마크크로네"],
        "AED": ["디르함"],
        "SAR": ["리얄"],
        "THB": ["바트", "태국바트"],
        "VND": ["동", "베트남동"],
        "IDR": ["루피아", "인도네시아루피아"],
        "BRL": ["헤알", "레알", "브라질헤알"],
        "BTC": ["비트코인", "비트"],
        "ETH": ["이더리움", "이더"],
        "SOL": ["솔라나"],
        "XRP": ["리플"],
        "DOGE": ["도지", "도지코인"],
        "USDT": ["테더"],
        "SATS": ["사토시"]
    ]

    /// Lookup by lowercased ident, generated data first so the hand-written tables above win.
    static let byName: [String: CurrencyDef] = {
        var defs: [String: CurrencyDef] = [:]
        var table: [String: CurrencyDef] = [:]
        defs.reserveCapacity(CurrencyData.all.count + crypto.count)
        table.reserveCapacity(CurrencyData.all.count + CurrencyData.aliases.count + crypto.count)
        for entry in CurrencyData.all {
            let def = CurrencyDef(code: entry.code, name: entry.name)
            defs[entry.code] = def
            table[entry.code.lowercased()] = def
        }
        for (word, code) in CurrencyData.aliases { table[word] = defs[code] }
        // Auto-register Korean localized names (full spaceless + unique trailing unit noun).
        let koLocale = Locale(identifier: "ko")
        var koUnitOwners: [String: [CurrencyDef]] = [:]
        for entry in CurrencyData.all {
            guard let def = defs[entry.code],
                let koName = koLocale.localizedString(forCurrencyCode: entry.code)
            else { continue }
            let spaceless = koName.replacingOccurrences(of: " ", with: "")
            if !spaceless.isEmpty { table[spaceless] = def }
            if let lastWord = koName.split(separator: " ").last.map(String.init), lastWord != spaceless {
                koUnitOwners[lastWord, default: []].append(def)
            }
        }
        for (unit, owners) in koUnitOwners where owners.count == 1 {
            table[unit] = owners[0]
        }
        // After the generated nouns, so a ticker beats one: `sol` is Solana, `soles` stays PEN.
        for entry in crypto {
            let def = CurrencyDef(code: entry.code, name: entry.name)
            defs[entry.code] = def
            table[entry.code.lowercased()] = def
            for word in entry.aliases { table[word] = def }
        }
        defs[satoshi.code] = satoshi
        table[satoshi.code.lowercased()] = satoshi
        for (code, words) in contested {
            guard let def = defs[code] else { continue }
            for word in words { table[word] = def }
        }
        for (code, words) in isoNames {
            guard let def = defs[code] else { continue }
            for word in words { table[word] = def }
        }
        for (code, words) in signCodes {
            guard let def = defs[code] else { continue }
            for word in words { table[word] = def }
        }
        for (code, words) in koreanContested {
            guard let def = defs[code] else { continue }
            for word in words { table[word] = def }
        }
        return table
    }()
}
