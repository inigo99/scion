// Foundation's text for people, in Swift: numbers, sizes, durations, lists and dates in English and Spanish; Markdown, attributed strings, scanners. Prints "FORMATS OK".
import Foundation
var fails = 0
func same(_ a: String, _ b: String, _ line: Int = #line) { if a.replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "\u{202f}", with: " ") != b { fails += 1; print("line \(line): \(a) and not \(b)") } }
let en = Locale(identifier: "en_US"), es = Locale(identifier: "es_ES")

same(1234567.formatted(.number.locale(en)), "1,234,567"); same(1234567.formatted(.number.locale(es)), "1.234.567"); same(1234567.formatted(.number.grouping(.never)), "1234567")
same((-1234.5).formatted(.number.locale(es).grouping(.never)), "-1234,5"); same(3.14159.formatted(.number.precision(.fractionLength(2)).locale(en)), "3.14"); same(0.1.formatted(.number.locale(en)), "0.1")
same(0.256.formatted(.percent.locale(en)), "25.6%"); same(0.256.formatted(.percent.precision(.fractionLength(0)).locale(es)), "26 %"); same(1500.0.formatted(.number.notation(.compactName).locale(en)), "1.5K")
same(1234.5.formatted(.currency(code: "EUR").locale(es)), "1234,50 €"); same((-3.0).formatted(.currency(code: "USD").locale(en)), "-$3.00"); same(7.formatted(.number.precision(.integerLength(3))), "007")
same(2.5.formatted(.number.rounded(rule: .up, increment: 1).locale(en)), "3"); same(12345.678.formatted(.number.precision(.significantDigits(3)).locale(en)), "12,300"); same(5.formatted(.number.sign(strategy: .always())), "+5")
same(Int64(1_500_000).formatted(.byteCount(style: .file)), "1.5 MB")

same(Duration.seconds(3725).formatted(.time(pattern: .hourMinuteSecond)), "1:02:05"); same(Duration.milliseconds(61_500).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2, fractionalSecondsLength: 1)).locale(en)), "01:01.5")
same(Duration.seconds(3725).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(en)), "1 hour, 2 minutes, 5 seconds"); same(Duration.seconds(3725).formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(es)), "1 hora y 2 minutos")
same(Duration.milliseconds(1500).formatted(.units(allowed: [.seconds], width: .narrow, fractionalPart: .show(length: 1)).locale(en)), "1.5s"); same(Duration.zero.formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(en)), "0 seconds")

same(["a", "b", "c"].formatted(.list(type: .and).locale(en)), "a, b, and c"); same(["a", "b", "c"].formatted(.list(type: .or).locale(es)), "a, b o c")
let day = Date(timeIntervalSinceNow: -86400 - 60)
same(day.formatted(.relative(presentation: .named).locale(en)), "yesterday"); same(day.formatted(.relative(presentation: .numeric).locale(es)), "hace 1 día")
let r = Date(timeIntervalSince1970: 0)..<Date(timeIntervalSince1970: 3700); same(r.formatted(.components(style: .narrow, fields: [.hour, .minute]).locale(en)), "1h 1m")
let t = Date(timeIntervalSince1970: 1_700_000_000); same(t.formatted(.iso8601.year().month().day()), "2023-11-14"); same(t.formatted(.iso8601), "2023-11-14T22:13:20Z")
same(try! Date("2023-11-14T22:13:20Z", strategy: .iso8601).timeIntervalSince1970.formatted(.number.grouping(.never)), "1700000000")
same(URL(string: "https://user@example.com:443/a/b?q=1")!.formatted(.url.scheme(.never)), "example.com/a/b")

let md = try! AttributedString(markdown: "Hola **gran _mundo_** y `x*y` [web](https://a.b/c) \\*no\\* snake_case_name")
same(String(md.characters[...]), "Hola gran mundo y x*y web *no* snake_case_name")
same(md.runs.map { "\($0[AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute.self]?.rawValue ?? 0)" }.joined(), "02304000"); same(md.runs.compactMap { $0[AttributeScopes.FoundationAttributes.LinkAttribute.self]?.absoluteString }.joined(), "https://a.b/c")
var a = AttributedString("ñandú 👩‍👩‍👧 z"); a.append(AttributedString("!")); same("\(a.characters.count)", "10"); same(String(a.characters.reversed()), "!z 👩‍👩‍👧 údnañ"); a.removeSubrange(a.startIndex..<a.characters.index(a.startIndex, offsetBy: 6)); same(String(a.characters[...]), "👩‍👩‍👧 z!")

let s = Scanner(string: "12 abc 0x1F 3.5"); same("\(s.scanInt() ?? 0) \(s.scanUpToString(" ") ?? "") \(s.scanUInt64(representation: .hexadecimal) ?? 0) \(s.scanDouble() ?? 0) \(s.isAtEnd)", "12 abc 31 3.5 true")
var m = AffineTransform(scale: 2); m.translate(x: 1, y: 1); same("\(m.transform(NSPoint(x: 1, y: 2)))", "(4.0, 6.0)")
same(String(data: "añ".data(using: .ascii, allowLossyConversion: true)!, encoding: .ascii)!, "an"); same("\(OperationQueue.main.now.date <= Date())", "true")
let nf = NumberFormatter(); nf.locale = es; nf.numberStyle = .decimal; same(nf.string(from: 12345.5)!, "12.345,5"); same("\(nf.number(from: "12.345,5") ?? 0)", "12345.5"); nf.numberStyle = .currency; same(nf.string(from: 12345.5)!, "12.345,50 €")
let n = 3; same(String(localized: "Tiene \(n) y \(1.5, format: .number.precision(.fractionLength(2)).locale(en))"), "Tiene 3 y 1.50")
print(fails == 0 ? "FORMATS OK" : "FORMATS: \(fails) FAILURES")
