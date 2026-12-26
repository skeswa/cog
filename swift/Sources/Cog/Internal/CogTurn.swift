// A turn is one synchronous, atomic state publication. Application turns begin
// at `Cogs.turn`; graph-owned system turns publish async status through the
// same flush machinery without pretending to be application writes.
//
// For example, if a turn writes `firstName` and `lastName`, its body stages
// both values. The flush then publishes both together, settles affected cogs,
// and runs reactions. Normal readers see the old pair before the flush and the
// new pair after it, never half of the update.
//
// A turn moves through two phases:
//
//   idle → accumulating writes → flushing changes and reactions → idle
//
// A nested turn joins the accumulating turn. Any application or system turn
// requested while flushing waits in one FIFO because consumers must finish the
// current completed revision before another becomes visible.

/// An identity only Cog can mint for one turn.
///
/// Ties a writer to the context's accumulating turn and prevents an escaped
/// writer from operating in a later one. Application code cannot construct a
/// matching token: the initializer is private to this file's minting.
///
/// A value rather than an object. Object identity did the same job and cost an
/// allocation and an isolated deallocation on every turn, which `M9-01`
/// measured. A monotonic integer is just as hard to forge because only the
/// context advances it.
#if !COG_ARENA_COMPACT
@usableFromInline
#endif
internal nonisolated struct CogTurnID: Hashable, Sendable {
  /// Position in the context's turn sequence, starting at one.
  fileprivate let rawValue: UInt64
}

/// The staged sources and identity collected while one turn accumulates.
///
/// Manual values and async status share arena rows. One ordered flush gives them
/// one revision before invalidation reaches UI boundaries and reactions.
#if !COG_ARENA_COMPACT
@usableFromInline
#endif
internal final class CogTurn {
  // Written out, and `nonisolated`, per the rule at the top of
  // `CogDescriptor.swift`. A synthesized `deinit` on a main-actor-isolated
  // class is main-actor-isolated too, so every deallocation asks the
  // concurrency runtime which executor it is on (`M9-13`).
  nonisolated deinit {}

  /// The unforgeable capability owned by writers for this exact turn.
  private(set) var id = CogTurnID(rawValue: 0)

  /// The diagnostic and history name of this outer turn.
  #if DEBUG
  /// The turn's diagnostic name.
  ///
  /// Debug-only storage: history and the turn-chain tracker consume the name
  /// from `startTurn`'s parameter, and no release path reads this property.
  /// Storing it in release caused a bridge retain and released the prior name
  /// on every turn, even though nothing read the string
  /// (M11-04). The trap that names an attempted turn (CYCLE-06) formats its
  /// message from the call-site parameter, not from this property.
  private(set) var name = ""
  #endif

  /// Arena source slots touched once in writer order by this turn.
  private var touchedArenaSources: ContiguousArray<CogArenaSlot> = []

  /// Creates the one turn object a context reuses for its whole life.
  init() {}

  /// Rebinds this object to a new turn.
  ///
  /// One object per context rather than one per turn, so the staged-source
  /// buffers keep their capacity instead of growing from zero on each write.
  /// Turns never overlap. A nested turn joins the open turn, while a turn
  /// requested during a flush waits in the queue. One object can therefore
  /// hold all turn state.
  ///
  /// The buffers must already be empty: `flushPendingSources` drains them, and
  /// a turn that ended without flushing would otherwise leak its writes into
  /// the next one.
  func begin(id: CogTurnID, name: String) {
    assert(
      touchedArenaSources.isEmpty,
      "A Cog turn began while a previous turn's sources were staged."
    )
    self.id = id
    #if DEBUG
    self.name = name
    #endif
  }

  /// Registers one arena source whose pending typed cell must be published.
  ///
  /// ``CogArenaStateFlags/touched`` performs row-level deduplication before
  /// this method, keeping the flush list O(changed sources) without hashing.
  func touchArenaSource(_ source: CogArenaSlot) {
    touchedArenaSources.append(source)
  }

  /// Publishes all staged slots under one newly assigned graph revision.
  ///
  /// Revision advances even for an empty system turn because the named pending
  /// transition remains part of global turn order. Each source decides whether
  /// its staged value changes and which consumers to invalidate.
  func flushPendingSources(in cogs: Cogs) {
    cogs.advanceRevision()
    cogs.arenaCore.flushPendingSources(touchedArenaSources)
    touchedArenaSources.removeAll(keepingCapacity: true)
  }
}

/// The mechanism scope whose retirement invalidates one deferred turn.
///
/// A controller-originated turn that arrives during a flush cannot run yet, and
/// what happens between queuing and draining decides whether it may run at all.
/// If an earlier entry in the same FIFO retires the requesting scope — a session
/// replacement, a dismissed presentation, a torn-down mechanism — the queued
/// body belongs to a lifetime that no longer exists and must not execute.
///
/// The check is the exact scope **instance**, held weakly, never the domain
/// identity that selected it. Identities are reused: an app that returns to
/// session `A` after `B` opens a second, different `A` child, and work queued by
/// the first must stay rejected. Instance identity says that; value equality
/// does not. A weak reference also rejects work whose scope has been released
/// outright, and keeps a queued body from reviving a dead subtree.
internal struct CogTurnOwner {
  /// The requesting scope, weakly held so a queued body cannot retain it.
  private weak var scope: MechanismScope?

  /// Records the scope that owns one deferred controller turn.
  internal init(_ scope: MechanismScope) {
    self.scope = scope
  }

  /// Whether the exact requesting scope instance may still write.
  ///
  /// Read immediately before the queued turn would start, so retirement that
  /// happened while the entry waited rejects it before any turn, revision,
  /// history entry, or writer body exists.
  internal var admitsQueuedWork: Bool {
    guard let scope else { return false }
    return !scope.isRetired
  }
}

/// One application or system turn body waiting for the active flush to finish.
///
/// Bodies are retained in arrival order and receive a fresh turn only after the
/// current flush, including all reactions, has returned the context to idle.
internal struct QueuedCogTurn {
  /// The history and diagnostic name preserved from the requesting operation.
  let name: String
  /// The deferred staging body, executed only in its fresh accumulating turn.
  let body: (CogTurn) -> Void
  /// The mechanism scope whose retirement rejects this entry, when one asked.
  ///
  /// `nil` for application turns opened on the runtime itself and for
  /// graph-owned system publication: neither belongs to a shorter lifetime, and
  /// a child must not gain ownership of an unrelated turn merely by having
  /// demanded the state it publishes.
  let owner: CogTurnOwner?
}

/// Where a context is in its turn lifecycle.
///
/// Accumulation permits nested application writes to join atomically. Flushing
/// closes writer mutation; new turns queue instead of re-entering propagation.
internal enum CogTurnPhase {
  /// No body, publication, Observation flush, or reaction flush is active.
  case idle
  /// An open writer boundary accepting nested writes into the same atomic turn.
  case accumulating
  /// A closed writer boundary publishing and propagating one completed revision.
  case flushing
}

// The phase carries no `CogTurn` payload on purpose. The context owns exactly
// one reused turn object, so a payload could only ever be `reusedTurn`, and
// storing a class in the enum made every phase transition retain and release
// it. A scalar phase plus the reused turn's own `id` check says the same
// thing with no ARC traffic on the steady path.

// Keep these as `fatalError`; `preconditionFailure` drops its message under
// optimization. See `Cogs.requireWriterTurn` in `Writer.swift`.

extension Cogs {
  /// Whether a graph-owned turn can flush without reentering graph evaluation.
  ///
  /// An idle context is not sufficient: a selector or reaction may be tracking
  /// outside a turn. System publication waits until both tracking and settlement
  /// have completed, so Observation and reactions never run through an active
  /// consumer. A popped pull frame still leaves its arena row on the computing
  /// path through recomputation, so arena settlement must be completely idle.
  internal var canRunSystemTurnImmediately: Bool {
    guard case .idle = turnPhase else { return false }
    return arenaCore.isSettlementIdle
  }

  /// Rejects an application operation before it can open a turn during automatic computation.
  ///
  /// The guard runs before state lookup or body execution. It keeps dependency
  /// capture and equality checks read-only, and a failed attempt cannot partly
  /// change the graph.
  internal func requireOutsideAutomaticComputation(forTurnNamed name: String) {
    let computingName = arenaCore.innermostComputingName
    if let cogName = computingName {
      fatalError(
        """
        Cog cannot start turn \(String(reflecting: name)) while automatic cog \(cogName) is \
        computing. Automatic computation may only read Cog state. Invoke this op outside \
        automatic computation, from event handling or a reaction.
        """
      )
    }
  }

  /// Runs one graph-owned turn without applying the public turn guard.
  ///
  /// Async status publication originates from automatic computation itself. It is
  /// still a named turn, but it is not an application write and therefore may
  /// be requested while the async selector is on the computation path. This
  /// exception is internal-only: it must stage runtime-owned status or perform
  /// a runtime-owned lifetime operation, never invoke an application operation
  /// or expose a writer.
  ///
  /// `owner` is supplied only when a mechanism controller requested the work, so
  /// a deferred entry whose scope is retired before it drains is rejected on the
  /// same rule as any other controller-originated turn.
  ///
  /// If another turn is active, queue rather than nest a flush. That preserves
  /// completed-turn reads and ensures pending, success, and failure each occupy
  /// their own visible revision. The same deferral applies while otherwise-idle
  /// selector or reaction tracking is active; the first safe outer boundary
  /// drains the preserved name and body in FIFO order.
  internal func withSystemTurn(
    _ name: String,
    owner: CogTurnOwner? = nil,
    _ body: @escaping (CogTurn) -> Void
  ) {
    // A retired context accepts no writes; see `Cogs.retire()`.
    guard !isRetired else { return }
    guard canRunSystemTurnImmediately else {
      queuedTurns.append(QueuedCogTurn(name: name, body: body, owner: owner))
      return
    }

    #if DEBUG
    turnChainTracker.beginChain()
    defer { turnChainTracker.endChain() }
    #endif

    runOuterTurn(named: name, body)
    drainQueuedTurns()
  }

  /// Drains deferred system publication at the first safe graph boundary.
  ///
  /// The queue also carries turns requested during an active flush; those stay
  /// owned by that outer turn and fail this guard until it returns to idle.
  /// Settlement and reaction completion both call this method because either
  /// can be the outermost synchronous scope that requested the deferred turn.
  internal func drainQueuedTurnsIfPossible() {
    guard !queuedTurns.isEmpty, canRunSystemTurnImmediately else { return }

    #if DEBUG
    turnChainTracker.beginChain()
    defer { turnChainTracker.endChain() }
    #endif

    drainQueuedTurns()
  }

  /// Joins an accumulating turn, or runs one new outer turn through its flush.
  ///
  /// Nested turns join the turn so a call tree still publishes atomically.
  /// Sibling turns start separate turns. Turns during flush enter the FIFO
  /// queue, allowing reaction write-back without reentrant propagation. Automatic
  /// computation rejects a turn before any of these paths run.
  internal func withTurn(
    _ name: String = #function,
    owner: CogTurnOwner? = nil,
    _ body: @escaping (CogTurn) -> Void
  ) {
    requireOutsideAutomaticComputation(forTurnNamed: name)
    // A retired context accepts no writes; see `Cogs.retire()`.
    guard !isRetired else { return }

    switch turnPhase {
    case .accumulating:
      // Joining an open turn runs now, in FIFO position, which is exactly the
      // case the admission rule preserves: a child write that executes before
      // its replacement is valid and is never rolled back afterward.
      body(reusedTurn)
      return

    case .flushing:
      queuedTurns.append(QueuedCogTurn(name: name, body: body, owner: owner))
      return

    case .idle:
      break
    }

    #if DEBUG
    turnChainTracker.beginChain()
    defer { turnChainTracker.endChain() }
    #endif

    runOuterTurn(named: name, body)
    drainQueuedTurns()
  }

  /// Joins or runs one turn whose body cannot outlive this call.
  ///
  /// The same sequence as ``withTurn(_:_:)`` minus the one case that forces a
  /// heap-allocated closure: a turn that arrives during a flush has to be
  /// stored and run later, and only an escaping body can be stored. Callers
  /// therefore test the phase first and route that case to `withTurn`, which is
  /// why reaching `.flushing` here is a Cog bug rather than a caller's mistake.
  ///
  /// `requireOutsideAutomaticComputation` is the caller's obligation, so the
  /// rejection message names the op rather than this seam.
  internal func withNonEscapingTurn(_ name: String, _ body: (CogTurn) -> Void) {
    switch turnPhase {
    case .accumulating:
      body(reusedTurn)
      return

    case .flushing:
      fatalError("Cog routed a non-escaping turn body into a flush, which cannot store it.")

    case .idle:
      break
    }

    #if DEBUG
    turnChainTracker.beginChain()
    defer { turnChainTracker.endChain() }
    #endif

    runOuterTurn(named: name, body)
    drainQueuedTurns()
  }

  /// Runs one idle → accumulating → flushing → idle transition.
  ///
  /// Flush order is part of correctness: publish staged state, settle and notify
  /// UI roots, offer changed exports, run reactions against that completed
  /// revision, then return idle.
  /// Reactions may enqueue write-back or async publication, but none may reenter
  /// this sequence; the caller drains them after `finishTurn`.
  private func runOuterTurn(named name: String, _ body: (CogTurn) -> Void) {
    let turn = startTurn(named: name)
    body(turn)
    startFlushing(turn.id)
    turn.flushPendingSources(in: self)
    flushObservationBoundaries()
    flushReactions()
    finishTurn(turn.id)

    #if DEBUG
    turnChainTracker.completeTurn()
    #endif
  }

  /// Runs queued turns in arrival order without recursively entering a flush.
  ///
  /// The indexed loop includes bodies appended by reactions in queued turns.
  /// This keeps one non-reentrant FIFO until the chain is empty. Entries stay in
  /// the array until all work ends, so appends cannot invalidate the index.
  ///
  /// Admission is rechecked here, immediately before an entry would start, and
  /// never earlier. A scope that was live when its op ran can be retired by an
  /// entry ahead of it in this same drain, so the decision belongs at the
  /// execution point. Rejection skips the entry entirely: no turn starts, the
  /// revision does not advance, no history entry appears, and the writer body
  /// never runs. Order is otherwise untouched — admitted entries keep their
  /// arrival order, and a replacement never overtakes an earlier write.
  private func drainQueuedTurns() {
    var index = 0
    while index < queuedTurns.count {
      let queued = queuedTurns[index]
      index += 1
      if let owner = queued.owner, !owner.admitsQueuedWork { continue }
      runOuterTurn(named: queued.name, queued.body)
    }
    queuedTurns.removeAll(keepingCapacity: true)
  }

  /// Starts a new outer turn while the context is idle.
  ///
  /// Only outer turns get a history entry and chain record; nested turns share
  /// their accumulating turn and therefore do not manufacture extra revisions.
  @discardableResult
  internal func startTurn(named name: String) -> CogTurn {
    guard case .idle = turnPhase else {
      fatalError("A new outer Cog turn can start only while its context is idle.")
    }

    nextTurnToken += 1
    let turn = reusedTurn
    turn.begin(id: CogTurnID(rawValue: nextTurnToken), name: name)
    turnPhase = .accumulating

    // Record when the turn is created. Nested turns do not reach this point,
    // and the entry precedes the work it caused.
    #if DEBUG
    arenaCore.recordHistoryTurn(named: name)
    turnChainTracker.recordTurn(named: name)
    #endif

    return turn
  }

  /// Closes the writer boundary and begins publication and propagation.
  internal func startFlushing(_ id: CogTurnID) {
    guard case .accumulating = turnPhase, reusedTurn.id == id else {
      fatalError("Only the context's accumulating Cog turn can start its flush.")
    }

    turnPhase = .flushing
  }

  /// Returns the context to idle only after publication and reactions finish.
  internal func finishTurn(_ id: CogTurnID) {
    guard case .flushing = turnPhase, reusedTurn.id == id else {
      fatalError("Only the context's flushing Cog turn can finish.")
    }

    turnPhase = .idle
  }
}
