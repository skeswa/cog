import Cog
import CogTesting
import Testing

// `Cogs.withAssembledCogs` is synchronous, so it can cover only the install.
// The async tests retire an isolated context with the same `retire()` call,
// after they have seen the old session's work suspend.

// MARK: - Fixtures

/// The library both sessions show; it starts empty in every context.
@MainActor private let _booksCog = Cog<[String]>.Manual { [] }

extension CogOps {
  /// Adds one book in its own turn.
  fileprivate func addBook(_ title: String) {
    turn { c in c[_booksCog] = c[_booksCog] + [title] }
  }

  /// Loads a book, then adds it: the shape of an op that outlives a sign-out.
  ///
  /// - Returns: What the op could still read after its await.
  fileprivate func loadBook(from gate: Gate) async -> [String] {
    let title = await gate.value()
    addBook(title)
    return peek(_booksCog)
  }
}

/// One network reply that the test delivers by hand.
///
/// It ignores cancellation, like a request the server already answered.
@MainActor
private final class Gate {
  /// Emits once a caller is about to wait, so a test never retires too early.
  let waiting: AsyncStream<Void>

  private let waitingContinuation: AsyncStream<Void>.Continuation

  private var reply: CheckedContinuation<String, Never>?

  init() {
    (waiting, waitingContinuation) = AsyncStream.makeStream(of: Void.self)
  }

  /// Suspends the caller until the test delivers a reply.
  func value() async -> String {
    await withCheckedContinuation { continuation in
      reply = continuation
      waitingContinuation.yield()
    }
  }

  /// Delivers the reply to the suspended caller.
  func succeed(_ value: String) {
    reply?.resume(returning: value)
    reply = nil
  }
}

/// Counts how many times one async operation began.
@MainActor
private final class StartCount {
  private(set) var count = 0

  /// Notes that the operation began.
  func record() {
    count += 1
  }
}

/// A disk shared by both sessions, so an old writer could damage a new one.
@MainActor
private final class Disk {
  /// The last library written.
  var books: [String] = []
}

/// Saves the library on every change.
@MainActor
private struct SavingMechanism: Mechanism {
  let disk: Disk

  func operate(_ m: MechanismController) {
    m.watch(_booksCog, initial: .skip) { _, books in disk.books = books }
  }
}

/// Runs one long op from a mechanism task and reports what it returned.
@MainActor
private struct LoadingMechanism: Mechanism {
  let gate: Gate
  let finished: @MainActor ([String]) -> Void

  func operate(_ m: MechanismController) {
    m.task(name: "load") {
      // Holding `m` strongly across the await is what an op called on a
      // controller does.
      await finished(m.loadBook(from: gate))
    }
  }
}

// MARK: - ONE-07

@MainActor
@Test func `ONE-07 reassembling installs an empty context and stops the old one`() {
  let disk = Disk()
  Cogs.withAssembledCogs(mechanisms: [SavingMechanism(disk: disk)]) { old in
    old.addBook("Dune")
    #expect(disk.books == ["Dune"])

    let new = Cogs.reassemble(retiring: old, mechanisms: [SavingMechanism(disk: disk)])

    #expect(Cogs.isAssembledCogs(new))
    #expect(!Cogs.isAssembledCogs(old))
    #expect(new.peek(_booksCog) == [])

    new.addBook("Emma")
    old.addBook("Ulysses")
    old.turn(_booksCog, to: ["Ulysses"])

    #expect(old.peek(_booksCog) == ["Dune"])
    #expect(new.peek(_booksCog) == ["Emma"])
    #expect(disk.books == ["Emma"])
  }
}

// MARK: - ONE-08

@MainActor
@Test func `ONE-08 an op that outlives its context cannot touch the next session`() async {
  let disk = Disk()
  let gate = Gate()
  var waiting = gate.waiting.makeAsyncIterator()
  let old = Cogs.forTesting(mechanisms: [SavingMechanism(disk: disk)])
  old.addBook("Dune")
  let pending = Task { @MainActor in await old.loadBook(from: gate) }
  await waiting.next()

  old.retire()
  let new = Cogs.forTesting(mechanisms: [SavingMechanism(disk: disk)])
  new.addBook("Emma")
  gate.succeed("Ulysses")
  let seen = await pending.value

  #expect(seen == ["Dune"])
  #expect(new.peek(_booksCog) == ["Emma"])
  #expect(disk.books == ["Emma"])
}

// MARK: - ONE-09

@MainActor
@Test func `ONE-09 a retired context finishes its async work and starts no more`() async {
  let work = ControlledWork<Int>()
  var starts = work.starts.makeAsyncIterator()
  let forecastCog = Cog<Int>.Async(default: 0, name: "forecast") { _ in work.makeWork() }
  let otherStarts = StartCount()
  let otherCog = Cog<Int>.Async(default: 5, name: "other") { _ in
    .run {
      await otherStarts.record()
      return 6
    }
  }
  let cogs = Cogs.forTesting()
  var books = cogs.values(of: _booksCog).makeAsyncIterator()
  #expect(await books.next() == [])
  let inFlight = cogs.refresh(forecastCog)
  #expect(await starts.next() == 0)

  cogs.retire()

  guard case .released = await inFlight.outcome else {
    Issue.record("the refresh in flight should resolve as released")
    return
  }
  let checked = MainActorCleanupAcknowledgement()
  cogs.acknowledgeNextAsyncCompletionCheck(with: checked)
  work.succeed(0, with: 72)
  try? await checked.wait()
  #expect(cogs.peek(forecastCog) == 0)

  guard case .released = await cogs.refresh(otherCog).outcome else {
    Issue.record("a refresh asked of a retired context should resolve as released")
    return
  }
  #expect(cogs.peek(otherCog) == 5)
  #expect(cogs.status.peek(otherCog).isLoading)
  // Work started above would have been queued before this task, so waiting for
  // the task gives it time to run.
  await Task { @MainActor in }.value
  #expect(otherStarts.count == 0)
  #expect(await books.next() == nil)
  var late = cogs.values(of: _booksCog).makeAsyncIterator()
  #expect(await late.next() == nil)
}

// MARK: - ONE-10

@MainActor
@Test func `ONE-10 a mechanism op suspended through retirement resumes and reads safely`()
  async
{
  let gate = Gate()
  var waiting = gate.waiting.makeAsyncIterator()
  let (results, continuation) = AsyncStream.makeStream(of: [String].self)
  var result = results.makeAsyncIterator()
  let cogs = Cogs.forTesting(
    mechanisms: [LoadingMechanism(gate: gate) { continuation.yield($0) }]
  )
  cogs.addBook("Dune")
  await waiting.next()

  cogs.retire()
  gate.succeed("Ulysses")

  // Without the retired-context rule, the op's `peek` stops the process.
  #expect(await result.next() == ["Dune"])
}

// MARK: - ONE-11

@Test func `ONE-11 only the installed context can be retired, and only once`() async {
  let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
    await MainActor.run {
      let first = Cogs.assemble()
      _ = Cogs.reassemble(retiring: first)
      _ = Cogs.reassemble(retiring: first)
    }
  }

  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("not the app's installed"), "stderr was: \(stderr)")
}

// MARK: - ONE-12

@Test func `ONE-12 reassembling from inside a turn traps`() async {
  let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
    await MainActor.run {
      let cogs = Cogs.assemble()
      cogs.turn { _ in _ = Cogs.reassemble(retiring: cogs) }
    }
  }

  let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(stderr.contains("cannot retire a context while"), "stderr was: \(stderr)")
}
