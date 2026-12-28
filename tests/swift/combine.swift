// combine.swift: scion's Combine (publishers, operators, subjects, @Published/ObservableObject, Dispatch and RunLoop
// schedulers, NotificationCenter and Timer). Prints "COMBINE OK" when every check passes.
import Combine
import Foundation

var failures = 0
func ok(_ c: Bool, _ what: String) { if !c { print("FAIL: \(what)"); failures += 1 } }

final class Model: ObservableObject {
    @Published var name = "a"
    @Published var count = 0
}

var bag = Set<AnyCancellable>()
var seen: [Int] = []
[1, 2, 3, 4, 5, 6].publisher.filter { $0 % 2 == 0 }.map { $0 * 10 }.sink { seen.append($0) }.store(in: &bag)
ok(seen == [20, 40, 60], "sequence + filter + map")

var merged: [Int] = []
let s1 = PassthroughSubject<Int, Never>(), s2 = PassthroughSubject<Int, Never>()
s1.merge(with: s2).sink { merged.append($0) }.store(in: &bag)
s1.send(1); s2.send(2); s1.send(3)
ok(merged == [1, 2, 3], "merge")

var pairs: [String] = []
let cv = CurrentValueSubject<Int, Never>(1)
cv.combineLatest(Just("x")).map { "\($0)\($1)" }.sink { pairs.append($0) }.store(in: &bag)
cv.send(2)
ok(pairs == ["1x", "2x"], "combineLatest + CurrentValueSubject")
var triples: [String] = []
let t1 = PassthroughSubject<Int, Never>(), t2 = PassthroughSubject<String, Never>(), t3 = PassthroughSubject<Bool, Never>()
Publishers.CombineLatest3(t1, t2, t3).map { "\($0)\($1)\($2)" }.sink { triples.append($0) }.store(in: &bag)
t1.send(1); t2.send("a"); t3.send(true); t1.send(2)
ok(triples == ["1atrue", "2atrue"], "CombineLatest3 (\(triples))")

var deduped: [Int] = []
[1, 1, 2, 2, 3].publisher.removeDuplicates().dropFirst().sink { deduped.append($0) }.store(in: &bag)
ok(deduped == [2, 3], "removeDuplicates + dropFirst")

let m = Model()
var changes = 0, names: [String] = []
m.objectWillChange.sink { changes += 1 }.store(in: &bag)
m.$name.sink { names.append($0) }.store(in: &bag)
m.name = "b"; m.count = 3
ok(changes == 2, "objectWillChange")
ok(names == ["a", "b"], "@Published")

var finished = false
Just(5).first().sink(receiveCompletion: { if case .finished = $0 { finished = true } }, receiveValue: { _ in }).store(in: &bag)
ok(finished, "Just + first + completion")

// schedulers: debounce on the main queue, Timer and NotificationCenter on the run loop
var debounced: [Int] = []
let bounce = PassthroughSubject<Int, Never>()
bounce.debounce(for: .milliseconds(50), scheduler: DispatchQueue.main).sink { debounced.append($0) }.store(in: &bag)
bounce.send(1); bounce.send(2); bounce.send(3)
var ticks = 0
Timer.publish(every: 0.02, on: .main, in: .common).autoconnect().sink { _ in ticks += 1 }.store(in: &bag)
var notes = 0
NotificationCenter.default.publisher(for: Notification.Name("test")).sink { _ in notes += 1 }.store(in: &bag)
NotificationCenter.default.post(name: Notification.Name("test"), object: nil)
var delayed = false
Just(1).delay(for: .milliseconds(20), scheduler: RunLoop.main).sink { _ in delayed = true }.store(in: &bag)
RunLoop.main.run(until: Date().addingTimeInterval(0.4))
ok(debounced == [3], "debounce on DispatchQueue.main")
ok(ticks >= 3, "Timer.publish")
ok(notes == 1, "NotificationCenter.publisher")
ok(delayed, "delay on RunLoop.main")

// flatMap, one failure type for another, key paths, and a result as a publisher
enum Oops: Error { case no }
var flat: [Int] = [], ends = 0
[1, 2, 3].publisher.flatMap { [$0, $0 * 10].publisher }.sink(receiveCompletion: { _ in ends += 1 }, receiveValue: { flat.append($0) }).store(in: &bag)
ok(flat == [1, 10, 2, 20, 3, 30] && ends == 1, "flatMap (\(flat), \(ends))")
let gates = [PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>()]; flat = []; ends = 0
gates.publisher.flatMap(maxPublishers: .max(1)) { $0 }.sink(receiveCompletion: { _ in ends += 1 }, receiveValue: { flat.append($0) }).store(in: &bag)
gates[1].send(9); gates[0].send(1); gates[0].send(completion: .finished); gates[1].send(2)
ok(flat == [1, 2] && ends == 0, "flatMap, one at a time (\(flat))"); gates[1].send(completion: .finished); ok(ends == 1, "flatMap ends with the last one")
var failed = false
Just(1).setFailureType(to: Oops.self).flatMap { _ in Result<Int, Oops>.failure(.no).publisher }.sink(receiveCompletion: { if case .failure = $0 { failed = true } }, receiveValue: { _ in }).store(in: &bag)
ok(failed, "a failure inside flatMap")
var counts: [Int] = []; ["a", "bcd"].publisher.map(\.count).sink { counts.append($0) }.store(in: &bag); Result<Int, Never>.success(7).publisher.sink { counts.append($0) }.store(in: &bag)
ok(counts == [1, 3, 7], "map of a key path, a result's publisher")

print(failures == 0 ? "COMBINE OK" : "COMBINE: \(failures) FAILURES")
