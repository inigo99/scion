// Regex (libswift_StringProcessing, _RegexParser and RegexBuilder, src/build_swift_extra.sh): literals, Regex(string),
// captures, String's regex algorithms and the RegexBuilder DSL. (tests/swift/swiftc.sh turns off the implicit import.)
import _StringProcessing
import RegexBuilder

var fails = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { fails += 1 } }

let date = #/(\d{4})-(\d{2})-(\d{2})/#
if let m = "released 2026-12-13, fixed".firstMatch(of: date) {
    check(m.1 == "2026" && m.2 == "12" && m.3 == "13", "a literal with captures")
} else { check(false, "a literal with captures") }
check("a1b22c333".replacing(#/\d+/#, with: "#") == "a#b#c#", "replacing")
check("one, two,three".split(separator: #/,\s*/#).map(String.init) == ["one", "two", "three"], "split")
let r = try! Regex("(?i)hello (\\w+)")
check("Say HELLO world".firstMatch(of: r).map { String($0.output[1].substring ?? "") } == "world", "Regex(string), case-insensitive")
check("abc".wholeMatch(of: #/[a-c]+/#) != nil && "abd".wholeMatch(of: #/[a-c]+/#) == nil, "wholeMatch")
check("caf\u{E9}".contains(#/\p{Script=Latin}+/#), "Unicode script properties")

let word = Reference(Substring.self)
let builder = Regex {
    "name: "
    Capture(as: word) { OneOrMore(.word) }
    Optionally { ", age: "; TryCapture { OneOrMore(.digit) } transform: { Int($0) } }
}
if let m = "name: Ana, age: 42".wholeMatch(of: builder) {
    check(m[word] == "Ana" && m.2 == 42, "RegexBuilder with a reference and a transform")
} else { check(false, "RegexBuilder with a reference and a transform") }
print(fails == 0 ? "REGEX OK" : "REGEX: \(fails) FAILURES")
