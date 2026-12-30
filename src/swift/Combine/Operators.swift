// The rest of Combine's operators, over the same pipe as those in Combine.swift. ponytail: once an operator waits for the end of what is above it (collect, last,
// count...) or puts another publisher in its place (catch, switchToLatest, retry), it asks for everything there is, whatever is asked of it.

extension _Pipe {
    /// goes on with another publisher, whose end is the end
    func follow<P: Publisher>(_ next: P) where P.Output == Down.Input, P.Failure == Down.Failure {
        upstream = nil
        next.receive(subscriber: AnySubscriber<P.Output, P.Failure>(receiveSubscription: { [self] s in if done { s.cancel() } else { upstream = s; s.request(.unlimited) } },
            receiveValue: { [self] v in emit(v); return .none },
            receiveCompletion: { [self] c in guard !done else { return }; done = true; upstream = nil; down.receive(completion: c) }))
    }
    /// at the end of what is above, and before that end is told
    func atEnd(_ f: @escaping () -> Void) { completionHook = { [unowned self] c in if case .finished = c { f() }; receive(completion: c) } }
}

extension Publishers {
    public struct MapError<Upstream: Publisher, Failure: Error>: Publisher {
        public typealias Output = Upstream.Output
        public let upstream: Upstream
        public let transform: (Upstream.Failure) -> Failure
        public init(upstream: Upstream, _ transform: @escaping (Upstream.Failure) -> Failure) { self.upstream = upstream; self.transform = transform }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: transform)
            p.body = { p, v in p.emit(v); return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct TryMap<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error
        public let upstream: Upstream
        public let transform: (Upstream.Output) throws -> Output
        public init(upstream: Upstream, transform: @escaping (Upstream.Output) throws -> Output) { self.upstream = upstream; self.transform = transform }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            p.body = { p, v in do { p.emit(try transform(v)); return true } catch { p.finish(.failure(error)); return true } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct TryCompactMap<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error
        public let upstream: Upstream
        public let transform: (Upstream.Output) throws -> Output?
        public init(upstream: Upstream, transform: @escaping (Upstream.Output) throws -> Output?) { self.upstream = upstream; self.transform = transform }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            p.body = { p, v in do { guard let x = try transform(v) else { return false }; p.emit(x); return true } catch { p.finish(.failure(error)); return true } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct TryFilter<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Error
        public let upstream: Upstream
        public let isIncluded: (Upstream.Output) throws -> Bool
        public init(upstream: Upstream, isIncluded: @escaping (Upstream.Output) throws -> Bool) { self.upstream = upstream; self.isIncluded = isIncluded }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            p.body = { p, v in do { guard try isIncluded(v) else { return false }; p.emit(v); return true } catch { p.finish(.failure(error)); return true } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Scan<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let initialResult: Output
        public let nextPartialResult: (Output, Upstream.Output) -> Output
        public init(upstream: Upstream, initialResult: Output, nextPartialResult: @escaping (Output, Upstream.Output) -> Output) { self.upstream = upstream; self.initialResult = initialResult; self.nextPartialResult = nextPartialResult }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var r = initialResult
            p.body = { p, v in r = nextPartialResult(r, v); p.emit(r); return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct TryScan<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Error
        public let upstream: Upstream
        public let initialResult: Output
        public let nextPartialResult: (Output, Upstream.Output) throws -> Output
        public init(upstream: Upstream, initialResult: Output, nextPartialResult: @escaping (Output, Upstream.Output) throws -> Output) { self.upstream = upstream; self.initialResult = initialResult; self.nextPartialResult = nextPartialResult }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            var r = initialResult
            p.body = { p, v in do { r = try nextPartialResult(r, v); p.emit(r); return true } catch { p.finish(.failure(error)); return true } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Reduce<Upstream: Publisher, Output>: Publisher {
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let initial: Output
        public let nextPartialResult: (Output, Upstream.Output) -> Output
        public init(upstream: Upstream, initial: Output, nextPartialResult: @escaping (Output, Upstream.Output) -> Output) { self.upstream = upstream; self.initial = initial; self.nextPartialResult = nextPartialResult }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var r = initial
            p.body = { _, v in r = nextPartialResult(r, v); return false }
            p.atEnd { p.emit(r) }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Collect<Upstream: Publisher>: Publisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public init(upstream: Upstream) { self.upstream = upstream }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var all: [Upstream.Output] = []
            p.body = { _, v in all.append(v); return false }
            p.atEnd { p.emit(all) }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct CollectByCount<Upstream: Publisher>: Publisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let count: Int
        public init(upstream: Upstream, count: Int) { self.upstream = upstream; self.count = count }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var some: [Upstream.Output] = []
            p.body = { p, v in some.append(v); if some.count < count { return false }; let s = some; some = []; p.emit(s); return true }
            p.atEnd { if !some.isEmpty { p.emit(some) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Count<Upstream: Publisher>: Publisher {
        public typealias Output = Int
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public init(upstream: Upstream) { self.upstream = upstream }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var n = 0
            p.body = { _, _ in n += 1; return false }
            p.atEnd { p.emit(n) }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct IgnoreOutput<Upstream: Publisher>: Publisher {
        public typealias Output = Never
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public init(upstream: Upstream) { self.upstream = upstream }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            p.body = { _, _ in false }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Last<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public init(upstream: Upstream) { self.upstream = upstream }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var l: Upstream.Output?
            p.body = { _, v in l = v; return false }
            p.atEnd { if let l { p.emit(l) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct LastWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var l: Upstream.Output?
            p.body = { _, v in if predicate(v) { l = v }; return false }
            p.atEnd { if let l { p.emit(l) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct FirstWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            p.body = { p, v in guard predicate(v) else { return false }; p.emit(v); p.finish(); return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Contains<Upstream: Publisher>: Publisher where Upstream.Output: Equatable {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let output: Upstream.Output
        public init(upstream: Upstream, output: Upstream.Output) { self.upstream = upstream; self.output = output }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var found = false
            p.body = { p, v in guard v == output else { return false }; found = true; p.emit(true); p.finish(); return true }
            p.atEnd { if !found { p.emit(false) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct ContainsWhere<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var found = false
            p.body = { p, v in guard predicate(v) else { return false }; found = true; p.emit(true); p.finish(); return true }
            p.atEnd { if !found { p.emit(false) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct AllSatisfy<Upstream: Publisher>: Publisher {
        public typealias Output = Bool
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var all = true
            p.body = { p, v in if predicate(v) { return false }; all = false; p.emit(false); p.finish(); return true }
            p.atEnd { if all { p.emit(true) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Comparison<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let areInIncreasingOrder: (Upstream.Output, Upstream.Output) -> Bool
        public init(upstream: Upstream, areInIncreasingOrder: @escaping (Upstream.Output, Upstream.Output) -> Bool) { self.upstream = upstream; self.areInIncreasingOrder = areInIncreasingOrder }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var best: Upstream.Output?
            p.body = { _, v in if best.map({ areInIncreasingOrder($0, v) }) ?? true { best = v }; return false }
            p.atEnd { if let best { p.emit(best) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Output<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let range: CountableRange<Int>
        public init(upstream: Upstream, range: CountableRange<Int>) { self.upstream = upstream; self.range = range }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var i = 0; let range = range
            if range.isEmpty { p.down.receive(subscription: p); p.finish(); return }
            p.body = { p, v in let here = range.contains(i); i += 1; if here { p.emit(v) }; if i >= range.upperBound { p.finish() }; return here }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct DropWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var going = false
            p.body = { p, v in if !going && predicate(v) { return false }; going = true; p.emit(v); return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct PrefixWhile<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let predicate: (Upstream.Output) -> Bool
        public init(upstream: Upstream, predicate: @escaping (Upstream.Output) -> Bool) { self.upstream = upstream; self.predicate = predicate }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            p.body = { p, v in if predicate(v) { p.emit(v) } else { p.finish() }; return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct ReplaceEmpty<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let output: Upstream.Output
        public init(upstream: Upstream, output: Upstream.Output) { self.upstream = upstream; self.output = output }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            var empty = true
            p.body = { p, v in empty = false; p.emit(v); return true }
            p.atEnd { if empty { p.emit(output) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct ReplaceError<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Never
        public let upstream: Upstream
        public let output: Upstream.Output
        public init(upstream: Upstream, output: Upstream.Output) { self.upstream = upstream; self.output = output }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { _ in fatalError() })
            p.body = { p, v in p.emit(v); return true }
            p.completionHook = { c in if case .failure = c { p.emit(output) }; p.receive(completion: .finished) }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct AssertNoFailure<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Never
        public let upstream: Upstream
        public let prefix: String
        public let file: StaticString
        public let line: UInt
        public init(upstream: Upstream, prefix: String, file: StaticString, line: UInt) { self.upstream = upstream; self.prefix = prefix; self.file = file; self.line = line }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { _ in fatalError() })
            p.mapFailure = { e in fatalError("\(prefix)\(prefix.isEmpty ? "" : " ")\(e)", file: file, line: line) }
            p.body = { p, v in p.emit(v); return true }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Catch<Upstream: Publisher, NewPublisher: Publisher>: Publisher where Upstream.Output == NewPublisher.Output {
        public typealias Output = Upstream.Output
        public typealias Failure = NewPublisher.Failure
        public let upstream: Upstream
        public let handler: (Upstream.Failure) -> NewPublisher
        public init(upstream: Upstream, handler: @escaping (Upstream.Failure) -> NewPublisher) { self.upstream = upstream; self.handler = handler }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { _ in fatalError() })
            p.body = { p, v in p.emit(v); return true }
            p.completionHook = { c in if case .failure(let e) = c { p.follow(handler(e)) } else { p.receive(completion: .finished) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct TryCatch<Upstream: Publisher, NewPublisher: Publisher>: Publisher where Upstream.Output == NewPublisher.Output {
        public typealias Output = Upstream.Output
        public typealias Failure = Error
        public let upstream: Upstream
        public let handler: (Upstream.Failure) throws -> NewPublisher
        public init(upstream: Upstream, handler: @escaping (Upstream.Failure) throws -> NewPublisher) { self.upstream = upstream; self.handler = handler }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            p.body = { p, v in p.emit(v); return true }
            p.completionHook = { c in
                guard case .failure(let e) = c else { p.receive(completion: .finished); return }
                do { p.follow(try handler(e).mapError { $0 as Error }) } catch { p.finish(.failure(error)) }
            }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Retry<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let retries: Int?
        public init(upstream: Upstream, retries: Int?) { self.upstream = upstream; self.retries = retries }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            p.body = { p, v in p.emit(v); return true }
            p.completionHook = { c in if case .failure = c, (retries ?? 1) > 0 { p.follow(Retry(upstream: upstream, retries: retries.map { $0 - 1 })) } else { p.receive(completion: c) } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct Decode<Upstream: Publisher, Output: Decodable, Coder: TopLevelDecoder>: Publisher where Upstream.Output == Coder.Input {
        public typealias Failure = Error
        public let upstream: Upstream
        private let decoder: Coder
        public init(upstream: Upstream, decoder: Coder) { self.upstream = upstream; self.decoder = decoder }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber, mapFailure: { $0 as Error })
            let d = decoder
            p.body = { p, v in do { p.emit(try d.decode(Output.self, from: v)); return true } catch { p.finish(.failure(error)); return true } }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    public struct SubscribeOn<Upstream: Publisher, Context: Scheduler>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, scheduler: Context, options: Context.SchedulerOptions?) { self.upstream = upstream; self.scheduler = scheduler; self.options = options }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            p.body = { p, v in p.emit(v); return true }
            let up = upstream
            scheduler.schedule(options: options) { up.receive(subscriber: p) }
        }
    }
}

extension Publishers {
    public struct Print<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let prefix: String
        public init(upstream: Upstream, prefix: String) { self.upstream = upstream; self.prefix = prefix }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Input == Output, S.Failure == Failure {
            let p = _Pipe<Upstream.Output, Upstream.Failure, S>(subscriber)
            let t = prefix.isEmpty ? "" : prefix + ": "
            p.body = { p, v in Swift.print("\(t)receive value: (\(v))"); p.emit(v); return true }
            p.completionHook = { c in if case .failure(let e) = c { Swift.print("\(t)receive error: (\(e))") } else { Swift.print("\(t)receive finished") }; p.receive(completion: c) }
            p.onCancel = { Swift.print("\(t)receive cancel") }
            upstream.receive(subscriber: p)
        }
    }
}

extension Publishers {
    /// the values of the last publisher that came
    public struct SwitchToLatest<P: Publisher, Upstream: Publisher>: Publisher where P == Upstream.Output, P.Failure == Upstream.Failure {
        public typealias Output = P.Output
        public typealias Failure = P.Failure
        public let upstream: Upstream
        public init(upstream: Upstream) { self.upstream = upstream }
        public func receive<S>(subscriber: S) where S: Subscriber, P.Output == S.Input, Upstream.Failure == S.Failure {
            let p = _Pipe<P, Upstream.Failure, S>(subscriber); var inner: AnyCancellable?, turn = 0, busy = false, ended = false
            p.body = { p, next in
                inner?.cancel(); inner = nil; turn += 1; let mine = turn; busy = true
                let c = next.sink(receiveCompletion: { c in
                    guard mine == turn else { return }; busy = false
                    if case .failure = c { p.finish(c) } else if ended { p.receive(completion: .finished) }
                }, receiveValue: { v in if mine == turn { p.emit(v) } })
                if mine == turn && busy { inner = c }
                return false
            }
            p.completionHook = { c in ended = true; if case .failure = c { inner?.cancel(); p.receive(completion: c) } else if !busy { p.receive(completion: c) } }
            p.onCancel = { turn += 1; inner?.cancel(); inner = nil }
            upstream.receive(subscriber: p)
        }
    }

    public struct Zip<A: Publisher, B: Publisher>: Publisher where A.Failure == B.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public init(_ a: A, _ b: B) { self.a = a; self.b = b }
        public func receive<S>(subscriber: S) where S: Subscriber, B.Failure == S.Failure, S.Input == (A.Output, B.Output) {
            let f = _Fan(subscriber, count: 2); var qa: [A.Output] = [], qb: [B.Output] = [], ea = false, eb = false
            subscriber.receive(subscription: f)
            func go() { while !qa.isEmpty && !qb.isEmpty { f.emit((qa.removeFirst(), qb.removeFirst())) }; if !f.done && ((ea && qa.isEmpty) || (eb && qb.isEmpty)) { f.done = true; f.cancelAll(); subscriber.receive(completion: .finished) } }
            f.attach(a, 0, { qa.append($0); go() }) { ea = true; go() }
            if !f.done { f.attach(b, 1, { qb.append($0); go() }) { eb = true; go() } }
        }
    }
    public struct Zip3<A: Publisher, B: Publisher, C: Publisher>: Publisher where A.Failure == B.Failure, B.Failure == C.Failure {
        public typealias Output = (A.Output, B.Output, C.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public init(_ a: A, _ b: B, _ c: C) { self.a = a; self.b = b; self.c = c }
        public func receive<S>(subscriber: S) where S: Subscriber, C.Failure == S.Failure, S.Input == (A.Output, B.Output, C.Output) { Zip(Zip(a, b), c).map { ($0.0, $0.1, $1) }.receive(subscriber: subscriber) }
    }
    public struct CombineLatest4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure {
        public typealias Output = (A.Output, B.Output, C.Output, D.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { self.a = a; self.b = b; self.c = c; self.d = d }
        public func receive<S>(subscriber: S) where S: Subscriber, D.Failure == S.Failure, S.Input == (A.Output, B.Output, C.Output, D.Output) { CombineLatest(CombineLatest3(a, b, c), d).map { ($0.0, $0.1, $0.2, $1) }.receive(subscriber: subscriber) }
    }

    /// one subscription above for all of those below
    final public class Multicast<Upstream: Publisher, SubjectType: Subject>: ConnectablePublisher where Upstream.Failure == SubjectType.Failure, Upstream.Output == SubjectType.Output {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        final public let upstream: Upstream
        final public let createSubject: () -> SubjectType
        private let lock = _Lock()
        private var subject: SubjectType?
        public init(upstream: Upstream, createSubject: @escaping () -> SubjectType) { self.upstream = upstream; self.createSubject = createSubject }
        private var shared: SubjectType { lock.run { if let s = subject { return s }; let s = createSubject(); subject = s; return s } }
        final public func receive<S>(subscriber: S) where S: Subscriber, SubjectType.Failure == S.Failure, SubjectType.Output == S.Input { shared.receive(subscriber: subscriber) }
        final public func connect() -> Cancellable {
            let s = shared; let c = upstream.sink(receiveCompletion: { s.send(completion: $0) }, receiveValue: { s.send($0) })
            return AnyCancellable { [self] in c.cancel(); lock.run { subject = nil } }
        }
    }
    final public class Share<Upstream: Publisher>: Publisher, Equatable {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        final public let upstream: Upstream
        private let all: Autoconnect<Multicast<Upstream, PassthroughSubject<Upstream.Output, Upstream.Failure>>>
        public init(upstream: Upstream) { self.upstream = upstream; all = Autoconnect(upstream: Multicast(upstream: upstream) { PassthroughSubject() }) }
        final public func receive<S>(subscriber: S) where S: Subscriber, Upstream.Failure == S.Failure, Upstream.Output == S.Input { all.receive(subscriber: subscriber) }
        public static func == (a: Share, b: Share) -> Bool { a === b }
    }
    public struct MakeConnectable<Upstream: Publisher>: ConnectablePublisher where Upstream.Failure == Never {
        public typealias Output = Upstream.Output
        public typealias Failure = Never
        private let inner: Multicast<Upstream, PassthroughSubject<Upstream.Output, Never>>
        public init(upstream: Upstream) { inner = Multicast(upstream: upstream) { PassthroughSubject() } }
        public func receive<S>(subscriber: S) where S: Subscriber, S.Failure == Never, Upstream.Output == S.Input { inner.receive(subscriber: subscriber) }
        public func connect() -> Cancellable { inner.connect() }
    }
}

extension Publisher {
    public func mapError<E>(_ transform: @escaping (Failure) -> E) -> Publishers.MapError<Self, E> where E: Error { .init(upstream: self, transform) }
    public func tryMap<T>(_ transform: @escaping (Output) throws -> T) -> Publishers.TryMap<Self, T> { .init(upstream: self, transform: transform) }
    public func tryCompactMap<T>(_ transform: @escaping (Output) throws -> T?) -> Publishers.TryCompactMap<Self, T> { .init(upstream: self, transform: transform) }
    public func tryFilter(_ isIncluded: @escaping (Output) throws -> Bool) -> Publishers.TryFilter<Self> { .init(upstream: self, isIncluded: isIncluded) }
    public func scan<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> Publishers.Scan<Self, T> { .init(upstream: self, initialResult: initialResult, nextPartialResult: nextPartialResult) }
    public func tryScan<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) throws -> T) -> Publishers.TryScan<Self, T> { .init(upstream: self, initialResult: initialResult, nextPartialResult: nextPartialResult) }
    public func reduce<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> Publishers.Reduce<Self, T> { .init(upstream: self, initial: initialResult, nextPartialResult: nextPartialResult) }
    public func collect() -> Publishers.Collect<Self> { .init(upstream: self) }
    public func collect(_ count: Int) -> Publishers.CollectByCount<Self> { .init(upstream: self, count: count) }
    public func count() -> Publishers.Count<Self> { .init(upstream: self) }
    public func ignoreOutput() -> Publishers.IgnoreOutput<Self> { .init(upstream: self) }
    public func last() -> Publishers.Last<Self> { .init(upstream: self) }
    public func last(where predicate: @escaping (Output) -> Bool) -> Publishers.LastWhere<Self> { .init(upstream: self, predicate: predicate) }
    public func first(where predicate: @escaping (Output) -> Bool) -> Publishers.FirstWhere<Self> { .init(upstream: self, predicate: predicate) }
    public func contains(where predicate: @escaping (Output) -> Bool) -> Publishers.ContainsWhere<Self> { .init(upstream: self, predicate: predicate) }
    public func allSatisfy(_ predicate: @escaping (Output) -> Bool) -> Publishers.AllSatisfy<Self> { .init(upstream: self, predicate: predicate) }
    public func max(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> Publishers.Comparison<Self> { .init(upstream: self, areInIncreasingOrder: areInIncreasingOrder) }
    public func min(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> Publishers.Comparison<Self> { .init(upstream: self) { areInIncreasingOrder($1, $0) } }
    public func prefix(_ maxLength: Int) -> Publishers.Output<Self> { .init(upstream: self, range: 0..<maxLength) }
    public func output(at index: Int) -> Publishers.Output<Self> { .init(upstream: self, range: index..<index + 1) }
    public func output<R>(in range: R) -> Publishers.Output<Self> where R: RangeExpression, R.Bound == Int { .init(upstream: self, range: range.relative(to: 0..<Int.max)) }
    public func prefix(while predicate: @escaping (Output) -> Bool) -> Publishers.PrefixWhile<Self> { .init(upstream: self, predicate: predicate) }
    public func drop(while predicate: @escaping (Output) -> Bool) -> Publishers.DropWhile<Self> { .init(upstream: self, predicate: predicate) }
    public func replaceEmpty(with output: Output) -> Publishers.ReplaceEmpty<Self> { .init(upstream: self, output: output) }
    public func replaceError(with output: Output) -> Publishers.ReplaceError<Self> { .init(upstream: self, output: output) }
    public func replaceNil<T>(with output: T) -> Publishers.Map<Self, T> where Output == T? { map { $0 ?? output } }
    public func assertNoFailure(_ prefix: String = "", file: StaticString = #file, line: UInt = #line) -> Publishers.AssertNoFailure<Self> { .init(upstream: self, prefix: prefix, file: file, line: line) }
    public func `catch`<P>(_ handler: @escaping (Failure) -> P) -> Publishers.Catch<Self, P> where P: Publisher, Output == P.Output { .init(upstream: self, handler: handler) }
    public func tryCatch<P>(_ handler: @escaping (Failure) throws -> P) -> Publishers.TryCatch<Self, P> where P: Publisher, Output == P.Output { .init(upstream: self, handler: handler) }
    public func retry(_ retries: Int) -> Publishers.Retry<Self> { .init(upstream: self, retries: retries) }
    public func decode<Item, Coder>(type: Item.Type, decoder: Coder) -> Publishers.Decode<Self, Item, Coder> where Item: Decodable, Coder: TopLevelDecoder, Output == Coder.Input { .init(upstream: self, decoder: decoder) }
    public func subscribe<S>(on scheduler: S, options: S.SchedulerOptions? = nil) -> Publishers.SubscribeOn<Self, S> where S: Scheduler { .init(upstream: self, scheduler: scheduler, options: options) }
    public func print(_ prefix: String = "", to stream: TextOutputStream? = nil) -> Publishers.Print<Self> { .init(upstream: self, prefix: prefix) }
    public func switchToLatest() -> Publishers.SwitchToLatest<Output, Self> where Output: Publisher, Output.Failure == Failure { .init(upstream: self) }
    public func zip<P>(_ other: P) -> Publishers.Zip<Self, P> where P: Publisher, Failure == P.Failure { .init(self, other) }
    public func zip<P, T>(_ other: P, _ transform: @escaping (Output, P.Output) -> T) -> Publishers.Map<Publishers.Zip<Self, P>, T> where P: Publisher, Failure == P.Failure { zip(other).map { transform($0.0, $0.1) } }
    public func zip<P, Q>(_ publisher1: P, _ publisher2: Q) -> Publishers.Zip3<Self, P, Q> where P: Publisher, Q: Publisher, Failure == P.Failure, P.Failure == Q.Failure { .init(self, publisher1, publisher2) }
    public func combineLatest<P, Q, R>(_ publisher1: P, _ publisher2: Q, _ publisher3: R) -> Publishers.CombineLatest4<Self, P, Q, R> where P: Publisher, Q: Publisher, R: Publisher, Failure == P.Failure, P.Failure == Q.Failure, Q.Failure == R.Failure { .init(self, publisher1, publisher2, publisher3) }
    public func share() -> Publishers.Share<Self> { .init(upstream: self) }
    public func multicast<S>(_ createSubject: @escaping () -> S) -> Publishers.Multicast<Self, S> where S: Subject, Failure == S.Failure, Output == S.Output { .init(upstream: self, createSubject: createSubject) }
    public func multicast<S>(subject: S) -> Publishers.Multicast<Self, S> where S: Subject, Failure == S.Failure, Output == S.Output { .init(upstream: self) { subject } }
}
extension Publisher where Output: Equatable { public func contains(_ output: Output) -> Publishers.Contains<Self> { .init(upstream: self, output: output) } }
extension Publisher where Output: Comparable {
    public func max() -> Publishers.Comparison<Self> { max(by: <) }
    public func min() -> Publishers.Comparison<Self> { min(by: <) }
}
extension Publisher where Failure == Never { public func makeConnectable() -> Publishers.MakeConnectable<Self> { .init(upstream: self) } }
