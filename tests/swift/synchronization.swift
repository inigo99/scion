// Synchronization: a Mutex held by many threads at once, atomics of integers, booleans and references. Prints "SYNCHRONIZATION OK".
import Dispatch
import Synchronization
final class Box: Sendable { let m = Mutex<[Int: Int]>([:]); let n = Atomic<Int>(0); let done = Atomic<Bool>(false) }
let b = Box()
DispatchQueue.concurrentPerform(iterations: 8) { i in for k in 0..<1000 { b.m.withLock { $0[k % 10, default: 0] += 1 }; b.n.wrappingAdd(i, ordering: .relaxed) } }
b.done.store(true, ordering: .releasing)
let sum = b.m.withLock { $0.values.reduce(0, +) }, (swapped, old) = b.n.compareExchange(expected: 28000, desired: 1, ordering: .acquiringAndReleasing)
print(sum == 8000 && swapped && old == 28000 && b.n.load(ordering: .relaxed) == 1 && b.done.load(ordering: .acquiring) && b.m.withLockIfAvailable { $0.count } == 10 ? "SYNCHRONIZATION OK" : "SYNCHRONIZATION FAILED \(sum) \(old)")
