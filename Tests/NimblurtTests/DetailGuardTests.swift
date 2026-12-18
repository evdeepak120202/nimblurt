import XCTest

@testable import Nimblurt

final class DetailGuardTests: XCTestCase {
    private func unchanged(_ original: String, _ edited: String, line: UInt = #line) {
        XCTAssertNil(DetailGuard.warning(original: original, edited: edited), line: line)
    }

    private func changed(
        _ original: String, _ edited: String, _ detail: String = "number", line: UInt = #line
    ) {
        for (a, b) in [(original, edited), (edited, original)] {
            let warning = DetailGuard.warning(original: a, edited: b)
            XCTAssertTrue(
                warning?.contains(detail) == true, "Unexpected warning: \(warning ?? "none")", line: line)
        }
    }

    func testOrderedNumbersIncludeDuplicatesAndLongIdentifiers() {
        changed("Send 2 to Sam, 4 to Jane", "Send 4 to Sam, 2 to Jane")
        changed("2 for pickup and another 2", "2 for pickup")
        changed("Reference 00721", "Reference 721")
        changed("Order 9007199254740992", "Order 9007199254740993")
        changed("Deadline Friday", "Deadline Friday at 4")
        unchanged("uh 25 for pickup please", "25 for pickup, please.")
    }

    func testMoneyAndRates() {
        unchanged("Pay $1,234.50", "Pay $1234.5.")
        unchanged("Pay €1.200,50", "Pay 1 200,50 €.")
        unchanged("₹12,34,567.00", "₹1234567")
        unchanged("100 rupees", "₹100")
        unchanged("Pay 30 dollars", "Pay $30.")
        unchanged("Rs. 20", "INR 20")
        unchanged("$5 million", "5 million dollars")
        changed("5 million dollars", "5 billion dollars")
        changed("50 dollars", "50 euros")
        unchanged("Rate .5 percent", "Rate 0.50 %.")
        changed("Total USD 42.00", "Total CAD 42.00")
        changed("Total €5.90", "Total €5.09")
        changed("Pay $50", "Pay 50")
        changed("Change −5%", "Change 5%")
        changed("Rate 12.50%", "Rate 12.50")
        changed("Length 1.234", "Length 1234")
    }

    func testTimeAndPhoneFormatting() {
        unchanged("Meet 9:05 p.m.", "Meet 21:05.")
        unchanged("At 7 pm", "At 7:00 PM.")
        unchanged("At 12:00 AM", "At 00:00.")
        changed("At 6:10 AM", "At 6:10 PM")
        changed("At 18:10:05", "At 18:10:06")
        unchanged("Call +1 (415) 555-0123", "Call +14155550123.")
        unchanged("Call +91 98888 77777", "Call +919888877777")
        changed("Call 415-555-0123", "Call (415) 555-0124")
        changed("Call +44 20 7777 4321", "Call +44 20 7777 4320")
    }

    func testAddressesAndCaseSensitivePaths() {
        unchanged("Email joe+work@EXAMPLE.com", "Email joe+work@example.com.")
        changed("Email joe+work@example.com", "Email joe@example.com", "email address")
        changed("Email joe+work@example.com", "Email Joe", "email address")
        unchanged("Go to https://EXAMPLE.com/Pay?q=3", "Go to https://example.com/Pay?q=3.")
        unchanged("Go to www.example.org", "Go to www.example.org/.")
        changed("Follow example.com/docs", "Follow example.com/news", "link")
        changed("Go to https://example.com/News", "Go to https://example.com/news", "link")
        changed("Go to https://example.com/4", "Go to https://example.com/3", "link")
    }

    func testNumberedListsDoNotMaskQuantities() {
        unchanged("2 apples and 3 pears", "1. 2 apples\n2. 3 pears")
        unchanged("Tea and milk", "(1) Tea\n(2) Milk")
        changed("Buy 2 apples and 3 pears", "1. Buy 2 apples\n2. Buy 4 pears")
        changed("Keep 1.50 and 2.25", "1.50 per day\n2.26 per night")
        changed("1. Open the app", "2. Open the app")
    }

    func testIdentifiersAndUnicode() {
        unchanged("Call fetchUser and API_KEY", "Call `fetchUser` and API_KEY.")
        changed("Check API_KEY", "Check API_ID", "code identifier")
        changed("Check userID", "Check userId", "code identifier")
        changed("Use v1.20", "Use v1.2", "code identifier")
        unchanged("नमस्ते १२४", "नमस्ते 124।")
        unchanged("نسبة ١٢٫٥٪", "نسبة 12.5%")
        changed("請發送 １０ 件", "請發送 １１ 件")
        changed("Écrire à élève@école.fr", "Écrire à élève@école.ca", "email address")
        unchanged("Café, demain", "☕ Café demain !")
    }

    func testWarningsNeverIncludeValues() {
        for value in ["contact@example.org", "https://example.org/secret", "4005550119", "API_SECRET"] {
            let warning = DetailGuard.warning(original: value, edited: "")
            XCTAssertNotNil(warning)
            XCTAssertFalse(warning?.contains(value) == true)
        }
    }
}
