/// The write capability for one accumulating turn.
///
/// A writer exists inside ``Cogs/turn(_:_:)``. Its subscript reads staged
/// values and stages writes until the outer turn body returns. Application
/// code cannot construct one.
///
/// All access is MainActor-isolated and names only ``Cog/Manual`` sources;
/// automatic cogs and read-only projections deliberately have no writer
/// subscript. A normal read sees the latest completed turn, but a writer read
/// sees this accumulating turn's most recently staged value so read-modify-write
/// operations compose correctly.
///
/// Do not save a writer in an escaping closure or `Task`. Reads and writes trap
/// after the turn body ends because the staged view no longer exists.
@MainActor
public struct Writer {
  /// The graph that owns the accumulating turn and source states.
  #if !COG_ARENA_COMPACT
  @usableFromInline
  #endif
  internal let cogs: Cogs

  /// The turn this writer may act on.
  ///
  /// Held strongly so object identity cannot be reused while a writer exists.
  #if !COG_ARENA_COMPACT
  @usableFromInline
  #endif
  internal let turnID: CogTurnID

  /// Reads or stages one manual source in this writer's turn.
  ///
  /// The getter returns the last value staged through this turn, or the latest
  /// completed value when the source has not been written yet. The setter
  /// replaces that staged value; only the final value reaches equality checks
  /// and the turn boundary. Reads and writes through an escaped writer trap
  /// in every build.
  ///
  /// - Parameter valueReference: The writable descriptor-and-key identity to
  ///   read or stage.
  #if !COG_ARENA_COMPACT
  @inlinable
  #endif
  public subscript<Value>(_ valueReference: Cog<Value>.Manual) -> Value {
    get { cogs.writerRead(valueReference, turnID: turnID) }
    nonmutating set { cogs.writerStage(valueReference, value: newValue, turnID: turnID) }
  }
}

extension Cogs {
  /// Starts or schedules one named, synchronous state transition.
  ///
  /// From idle, `body` starts a turn. A nested turn joins an accumulating
  /// turn. During a flush, it enters the FIFO queue as a later turn. That
  /// queued call returns immediately; the outer turn drains the queue before
  /// returning.
  ///
  /// The writer's changes cross the turn boundary together. Ops are
  /// `Cogs` methods that wrap this primitive. Normal reads made before the
  /// boundary still see the prior completed snapshot; reactions, automatic
  /// settlement, Observation notices, and debug history run only as the turn
  /// flushes.
  ///
  /// Calling `turn` during an automatic computation traps before `body` runs.
  /// The error names the active cog and attempted turn. The method is
  /// MainActor-isolated through `Cogs`; `body` is synchronous even though
  /// it is escaping for queued-turn storage.
  ///
  /// - Parameters:
  ///   - name: The turn name recorded for diagnostics and history. The
  ///     defaulted ``CogOps/turn(_:_:)`` sugar passes the calling
  ///     op's `#function`.
  ///   - body: The synchronous writes that make up the turn. The writer it
  ///     receives is valid only while that body is executing.
  public func turn(named name: String, _ body: @escaping (Writer) -> Void) {
    withTurn(name) { turn in
      body(Writer(cogs: self, turnID: turn.id))
    }
  }

  /// Opens one named turn owned by a mechanism scope's lifetime.
  ///
  /// The same boundary as ``turn(named:_:)`` with one addition: if the call
  /// arrives during a flush and has to wait in the FIFO, the entry remembers
  /// which scope asked. The drain rechecks that scope immediately before the
  /// entry would start, so a write queued by a child that an earlier entry then
  /// retired is discarded before it can open a turn, advance the revision, or
  /// run its writer body. An entry whose turn is already open joins it and runs
  /// now, which is the ordering rule: a child write that reaches its execution
  /// point before its replacement is valid and is never rolled back.
  ///
  /// ``MechanismController`` is the only caller; it has already rejected the
  /// call outright when its own scope was retired before the request.
  ///
  /// - Parameters:
  ///   - name: The turn name recorded for diagnostics and history, already
  ///     composed under the requesting mechanism's name path.
  ///   - owner: The scope whose retirement invalidates a deferred entry.
  ///   - body: The synchronous writes that make up the turn.
  internal func turn(
    named name: String,
    owner: MechanismScope,
    _ body: @escaping (Writer) -> Void
  ) {
    withTurn(name, owner: CogTurnOwner(owner)) { turn in
      body(Writer(cogs: self, turnID: turn.id))
    }
  }

  /// Writes one value to one manual source in its own turn, without building a closure.
  ///
  /// This shadows ``CogOps/turn(_:to:name:)`` for a caller whose static type
  /// is `Cogs`, which is every application write. The protocol-extension
  /// spelling remains for `any CogOps` and for a mechanism's controller.
  ///
  /// The protocol sugar reached this primitive through two escaping closures.
  /// `M9-01` measured both as heap allocations on every turn. Only a turn
  /// queued during a flush must escape, so only that path still allocates.
  ///
  /// - Parameters:
  ///   - valueReference: The state-owned source to update.
  ///   - value: The value to publish at the turn boundary.
  ///   - name: The turn name recorded for diagnostics and history.
  public func turn<Value>(
    _ valueReference: Cog<Value>.Manual,
    to value: Value,
    name: String = #function
  ) {
    requireOutsideAutomaticComputation(forTurnNamed: name)
    // A retired context accepts no writes; see `Cogs.retire()`.
    guard !isRetired else { return }

    // The context is MainActor-confined, and neither step below reaches user
    // code. The phase cannot change between this test and those calls.
    //
    // The queued path uses `withTurn` instead of the public `turn(named:)` op
    // primitive. CogLint forbids library code from calling that app-facing API.
    // Direct staging also avoids building a `Writer`.
    if case .flushing = turnPhase {
      withTurn(name) { turn in
        self.writerStage(valueReference, value: value, turnID: turn.id)
      }
      return
    }

    withNonEscapingTurn(name) { turn in
      writerStage(valueReference, value: value, turnID: turn.id)
    }
  }

  /// Reads the staged overlay after proving the writer belongs to the active turn.
  ///
  /// Validation precedes state lookup so an escaped writer cannot lazily create
  /// state outside its turn.
  #if !COG_ARENA_COMPACT
  @inlinable
  #endif
  internal func writerRead<Value>(_ valueReference: Cog<Value>.Manual, turnID: CogTurnID) -> Value {
    requireWriterTurn(turnID, usage: .reading, target: valueReference)

    return arenaCore.writerValue(for: valueReference)
  }

  /// Replaces a source's staged value and marks it touched once for this turn.
  ///
  /// Touching delegates deduplication to the turn, so repeated writes preserve
  /// the last staged value without duplicating turn-boundary work.
  #if !COG_ARENA_COMPACT
  @inlinable
  #endif
  internal func writerStage<Value>(
    _ valueReference: Cog<Value>.Manual,
    value: Value,
    turnID: CogTurnID
  ) {
    let turn = requireWriterTurn(turnID, usage: .writing, target: valueReference)

    arenaCore.writerStage(valueReference, value: value, in: turn, for: self)
  }

  /// The turn a writer may act on, or a trap if that turn is no longer open.
  ///
  /// A writer is valid while its ``CogTurnID`` matches the accumulating turn.
  ///
  /// The check runs in every build. A stale write would bypass settlement and
  /// notification; a stale read has no valid staged value to return.
  ///
  /// `fatalError` keeps the composed message under optimization, including
  /// `-Ounchecked`. `preconditionFailure` does not.
  #if !COG_ARENA_COMPACT
  @usableFromInline
  #endif
  @discardableResult
  internal func requireWriterTurn<Value>(
    _ turnID: CogTurnID,
    usage: WriterUsage,
    target valueReference: Cog<Value>.Manual
  ) -> CogTurn {
    guard case .accumulating = turnPhase, reusedTurn.id == turnID else {
      // Composed inside the autoclosure, so a live write pays nothing to build
      // a message it never prints.
      fatalError(escapedWriterMessage(usage: usage, target: valueReference))
    }
    return reusedTurn
  }
}

/// Which half of the writer subscript ran into an ended turn.
#if !COG_ARENA_COMPACT
@usableFromInline
#endif
internal enum WriterUsage {
  /// A read through a writer after its turn ended.
  case reading
  /// A write through a writer after its turn ended.
  case writing

  /// What the caller was doing, as the message says it.
  var attempt: String {
    switch self {
    case .reading: return "reading"
    case .writing: return "writing to"
    }
  }
}

/// What Cog says when a writer is used after its turn ended.
///
/// Names the escaped writer's target and tells the caller to open a new turn.
@MainActor
private func escapedWriterMessage<Value>(
  usage: WriterUsage,
  target valueReference: Cog<Value>.Manual
) -> String {
  """
  This Cog writer outlived the turn that created it, so \(usage.attempt) \
  \(escapedWriterTargetName(valueReference)) through it is not part of any turn. A writer \
  is valid only while the body of the turn that made it is still running, so \
  never stash one in a variable, capture it in an escaping closure, or carry \
  it into a Task. To write state now, call turn again and use the writer it \
  passes to your body.
  """
}

/// The source the escaped writer reached for, as a person would name it.
@MainActor
private func escapedWriterTargetName<Value>(_ valueReference: Cog<Value>.Manual) -> String {
  guard let key = valueReference.key else { return "\(valueReference.descriptor.label)" }
  return "\(valueReference.descriptor.label)[\(key.erased.base)]"
}
