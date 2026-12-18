import Foundation

/// Compare details in the order they were spoken. Repeated values matter, and
/// a number inside an address or identifier belongs to that whole token.
enum DetailGuard {
    static func warning(original: String, edited: String) -> String? {
        guard original != edited else { return nil }
        let before = details(original)
        let after = details(edited)
        if before.emails != after.emails {
            return "Kept your wording because cleanup changed an email address."
        }
        if before.links != after.links { return "Kept your wording because cleanup changed a link." }
        if before.code != after.code { return "Kept your wording because cleanup changed a code identifier." }
        if before.numbers != after.numbers { return "Kept your wording because cleanup changed a number." }
        return nil
    }

    private struct Details {
        var emails: [String] = []
        var links: [String] = []
        var code: [String] = []
        var numbers: [String] = []
    }

    private static let tokens: NSRegularExpression = {
        let domain = #"(?:[\p{L}\p{M}\d-]{1,63}\.)+[\p{L}\p{M}]{2,63}"#
        let email = #"(?<![\w.+%-])[\w][\w.'+%-]*@"# + domain
        let url =
            #"(?i)(?:https?://|www\.)[^\s<>"“”‘’。，、！？]+|(?<![\w.@-])"# + domain
            + #"(?::\d+)?(?:[/?#][^\s<>"“”‘’。，、！？]*)?"#
        let code = #"\b(?:[A-Za-z]\w*_[A-Za-z0-9_]+|[a-z]{2,}[A-Z][a-zA-Z0-9]+|[vV]\d+(?:\.\d+)+)\b"#
        let hour = #"(?:[01]?\d|2[0-3])"#
        let meridian = #"(?i:\h*[ap]\.?m\.?(?!\p{L}))"#
        let clock = #"(?<!\d)"# + hour + "(?::[0-5]\\d(?::[0-5]\\d)?(?:\(meridian))?|\(meridian))(?!\\d)"
        let phone =
            #"(?<![\d.,])(?:\+?\d{1,3}[\h-]?)?"#
            + #"(?:\(?\d{3}\)?[\h-]?\d{3}[\h-]?\d{4}|\d{3}\.\d{3}\.\d{4}|"#
            + #"\d{5}[\h-]\d{5}|\d{2}\h\d{4}\h\d{4}|\d{3}[\h-]\d{4})(?!\d)"#
        let currency = #"(?:\p{Sc}|(?<!\p{L})(?:USD|EUR|GBP|INR|CAD|AUD|NZD|JPY|CNY|CHF|AED|Rs\.?)(?!\p{L}))"#
        let unit = #"(?:[%٪‰]|(?i:percent|dollars?|euros?|rupees?|cents?|yen)\b|\#(currency))"#
        let scale = #"(?:\h+(?i:thousand|million|billion|trillion|lakhs?|crores?)\b)?"#
        let amount =
            #"(?:(?<!\d)[+−-])?(?:\#(currency)\h*[−-]?)?"#
            + #"(?:\d+(?: \d{3}(?!\d))*|\.\d+)(?:[.,٫٬]\d+)*"# + scale + #"(?:\h*\#(unit))?"#
        let expressions = [
            "(?<email>\(email))", "(?<link>\(url))", "(?<code>\(code))",
            "(?<clock>\(clock))", "(?<phone>\(phone))", "(?<amount>\(amount))",
        ]
        return try! NSRegularExpression(pattern: expressions.joined(separator: "|"))
    }()

    private static func details(_ text: String) -> Details {
        let source = removingListMarkers(text.precomposedStringWithCompatibilityMapping)
        var result = Details()
        for match in tokens.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let range = Range(match.range, in: source) else { continue }
            let token = String(source[range])
            func isKind(_ name: String) -> Bool { match.range(withName: name).location != NSNotFound }
            if isKind("email") {
                let parts = token.split(separator: "@")
                result.emails.append(String(parts[0]) + "@" + parts[1].lowercased())
            } else if isKind("link") {
                result.links.append(link(token))
            } else if isKind("code") {
                result.code.append(token)
            } else if isKind("clock") {
                result.numbers.append(time(asciiDigits(token)))
            } else if isKind("phone") {
                result.numbers.append(asciiDigits(token).filter { $0.isNumber || $0 == "+" })
            } else {
                result.numbers.append(amount(asciiDigits(token)))
            }
        }
        return result
    }

    // Ignore generated "1. … 2. …" lists only when several lines form a sequence.
    private static func removingListMarkers(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        let marker = try! NSRegularExpression(pattern: #"(?m)^\h*\(?(\d{1,3})[.)]\h+(?=\S)"#)
        let range = NSRange(text.startIndex..., in: text)
        let markers = marker.matches(in: text, range: range)
        guard markers.count >= 2 else { return text }
        for (index, match) in markers.enumerated() {
            guard let digits = Range(match.range(at: 1), in: text), Int(text[digits]) == index + 1 else {
                return text
            }
        }
        return marker.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    private static func link(_ token: String) -> String {
        var value = token
        while let last = value.last, ".,!?:;'…)]}".contains(last) { value.removeLast() }
        // Only a URL's scheme and host are case insensitive.
        let start = value.range(of: "://")?.upperBound ?? value.startIndex
        let suffix = value[start...].firstIndex(where: { "/?#".contains($0) }) ?? value.endIndex
        return value[..<suffix].lowercased() + (value[suffix...] == "/" ? "" : String(value[suffix...]))
    }

    private static func asciiDigits(_ token: String) -> String {
        String(
            token.compactMap { character in
                if character.isWhitespace { return nil }
                if let digit = character.wholeNumberValue, digit < 10 { return Character(String(digit)) }
                return character
            })
    }

    private static func time(_ token: String) -> String {
        let clock = token.lowercased().filter { $0 != "." }
        let parts = clock.prefix { $0.isNumber || $0 == ":" }.split(separator: ":").compactMap { Int($0) }
        guard var hour = parts.first else { return token }
        if clock.hasSuffix("am") || clock.hasSuffix("pm") {
            hour = hour % 12 + (clock.hasSuffix("pm") ? 12 : 0)
        }
        let minutes = parts.count > 1 ? parts[1] : 0
        let seconds = parts.count > 2 ? parts[2] : 0
        return "\(hour):\(minutes):\(seconds)"
    }

    // Work with strings to preserve leading zeros and the precision of long IDs.
    private static func amount(_ token: String) -> String {
        let value = token.lowercased().replacingOccurrences(of: "rs.", with: "₹")
            .replacingOccurrences(of: "percent", with: "%")
            .replacingOccurrences(of: "٪", with: "%").replacingOccurrences(of: "−", with: "-")
        var unit = value.filter { !$0.isNumber && !".,٫٬".contains($0) }
        for (word, symbol) in [("dollar", "$"), ("euro", "€"), ("rupee", "₹"), ("cent", "¢")] {
            unit.replace(word + "s", with: symbol)
            unit.replace(word, with: symbol)
        }
        unit.replace("inr", with: "₹")
        unit.replace("rs", with: "₹")
        unit.replace("eur", with: "€")
        unit.replace("usd", with: "$")
        unit.replace("gbp", with: "£")
        // "$5 million" and "5 million dollars" carry the same unit.
        let symbols = unit.filter { !$0.isLetter }
        unit = symbols + unit.filter { $0.isLetter }
        var digits = value.filter { $0.isNumber || ".,٫".contains($0) }.replacingOccurrences(
            of: "٫", with: ".")
        if digits.contains(",") {
            if let dot = digits.lastIndex(of: "."), let comma = digits.lastIndex(of: ","), dot > comma {
                digits.removeAll { $0 == "," }
            } else if digits.range(of: #"^[1-9]\d{0,2}(?:,\d{2,3})*,\d{3}$"#, options: .regularExpression)
                != nil
            {
                digits.removeAll { $0 == "," }
            } else if digits.filter({ $0 == "," }).count == 1 {
                digits.removeAll { $0 == "." }
                digits.replace(",", with: ".")
            }
        }
        if digits.first == "." { digits = "0" + digits }
        if digits.filter({ $0 == "." }).count == 1 {
            while digits.last == "0" { digits.removeLast() }
            if digits.last == "." { digits.removeLast() }
        }
        return unit + digits
    }
}
