// Observation (libswiftObservation, src/build_swift_extra.sh): an @Observable model (the toolchain's macro expands it),
// withObservationTracking telling a change of a property that was read, and not one of a property that was not.
import Observation

@Observable final class Model {
    var count = 0
    var name = "a"
}

var fails = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "ok   \(what)" : "FAIL \(what)"); if !ok { fails += 1 } }

let m = Model()
var changes = 0
withObservationTracking { _ = m.count } onChange: { changes += 1 }
m.name = "b"
check(changes == 0, "a property not read does not report")
m.count = 1
check(changes == 1, "a property read reports its change")
m.count = 2
check(changes == 1, "the tracking fires once")
check(m.count == 2 && m.name == "b", "the values")
print(fails == 0 ? "OBSERVATION OK" : "OBSERVATION: \(fails) FAILURES")
