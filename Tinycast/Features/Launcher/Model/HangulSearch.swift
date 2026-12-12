import Foundation

/// Native Swift port of toss/es-hangul search primitives: choseong, jamo disassembly, and 2-beolsik QWERTY.
enum HangulSearch {
    private static let hangulBase: UInt32 = 0xAC00
    private static let hangulEnd: UInt32 = 0xD7A3

    private static let choseongTable: [Character] = [
        "ㄱ", "ㄲ", "ㄴ", "ㄷ", "ㄸ", "ㄹ", "ㅁ", "ㅂ", "ㅃ",
        "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅉ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"
    ]

    private static let jungseongTable: [String] = [
        "ㅏ", "ㅐ", "ㅑ", "ㅒ", "ㅓ", "ㅔ", "ㅕ", "ㅖ", "ㅗ", "ㅗㅏ",
        "ㅗㅐ", "ㅗㅣ", "ㅛ", "ㅜ", "ㅜㅓ", "ㅜㅔ", "ㅜㅣ", "ㅠ", "ㅡ", "ㅡㅣ", "ㅣ"
    ]

    private static let jongseongTable: [String] = [
        "", "ㄱ", "ㄲ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ",
        "ㄹㅁ", "ㄹㅂ", "ㄹㅅ", "ㄹㅌ", "ㄹㅍ", "ㄹㅎ", "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ",
        "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"
    ]

    private static let choseongSet: Set<Character> = Set(choseongTable)

    /// Standard Korean 2-beolsik keyboard layout (preserving Shift for ㅃㅉㄸㄲㅆㅒㅖ).
    private static let qwertyMap: [Character: Character] = [
        "q": "ㅂ", "Q": "ㅃ", "w": "ㅈ", "W": "ㅉ", "e": "ㄷ", "E": "ㄸ",
        "r": "ㄱ", "R": "ㄲ", "t": "ㅅ", "T": "ㅆ", "y": "ㅛ", "Y": "ㅛ",
        "u": "ㅕ", "U": "ㅕ", "i": "ㅑ", "I": "ㅑ", "o": "ㅐ", "O": "ㅒ",
        "p": "ㅔ", "P": "ㅖ",
        "a": "ㅁ", "A": "ㅁ", "s": "ㄴ", "S": "ㄴ", "d": "ㅇ", "D": "ㅇ",
        "f": "ㄹ", "F": "ㄹ", "g": "ㅎ", "G": "ㅎ", "h": "ㅗ", "H": "ㅗ",
        "j": "ㅓ", "J": "ㅓ", "k": "ㅏ", "K": "ㅏ", "l": "ㅣ", "L": "ㅣ",
        "z": "ㅋ", "Z": "ㅋ", "x": "ㅌ", "X": "ㅌ", "c": "ㅊ", "C": "ㅊ",
        "v": "ㅍ", "V": "ㅍ", "b": "ㅠ", "B": "ㅠ", "n": "ㅜ", "N": "ㅜ",
        "m": "ㅡ", "M": "ㅡ"
    ]

    private static let compoundJamoExpansion: [Character: String] = [
        "ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ",
        "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ",
        "ㄽ": "ㄹㅅ", "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ"
    ]

    static func containsHangul(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (v >= hangulBase && v <= hangulEnd) || (v >= 0x3131 && v <= 0x3163)
        }
    }

    static func isChoseongOnly(_ text: String) -> Bool {
        let stripped = text.filter { !$0.isWhitespace }
        guard !stripped.isEmpty else { return false }
        return stripped.allSatisfy { choseongSet.contains($0) }
    }

    /// Extracts initial consonants (es-hangul `getChoseong`), stripping spaces for smooth matching.
    static func choseong(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for char in text {
            if char.isWhitespace { continue }
            if let scalar = char.unicodeScalars.first, char.unicodeScalars.count == 1,
                scalar.value >= hangulBase && scalar.value <= hangulEnd
            {
                let index = Int((scalar.value - hangulBase) / 588)
                result.append(choseongTable[index])
            } else {
                result.append(char)
            }
        }
        return result
    }

    /// Disassembles Hangul syllables and compound jamo into linear jamo (es-hangul `disassemble`).
    static func disassemble(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count * 3)
        for char in text {
            if let expanded = compoundJamoExpansion[char] {
                result.append(expanded)
                continue
            }
            if let scalar = char.unicodeScalars.first, char.unicodeScalars.count == 1,
                scalar.value >= hangulBase && scalar.value <= hangulEnd
            {
                let code = Int(scalar.value - hangulBase)
                let cho = code / 588
                let jung = (code % 588) / 28
                let jong = code % 28
                result.append(choseongTable[cho])
                result.append(jungseongTable[jung])
                if jong > 0 { result.append(jongseongTable[jong]) }
            } else {
                result.append(char)
            }
        }
        return result
    }

    /// Converts accidental English QWERTY typing into Korean 2-beolsik jamo (e.g. `apah` -> `ㅁㅔㅁㅗ`).
    static func qwertyToJamo(_ raw: String) -> String? {
        var hasLetter = false
        var result = ""
        result.reserveCapacity(raw.count)
        for char in raw {
            if let mapped = qwertyMap[char] {
                hasLetter = true
                result.append(mapped)
            } else if char.isWhitespace {
                result.append(char)
            } else {
                return nil
            }
        }
        return hasLetter ? result : nil
    }
}
