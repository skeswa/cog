/// How long an automatic declaration asks a context to keep each of its states.
///
/// Automatic cogs default to ``whileObserved(grace:)`` because Cog can compute
/// a released value again. That is wrong when the value is an object whose
/// identity matters. A service that holds one in-flight request, for example,
/// must not be replaced by a second instance after a quiet half minute.
/// Declare ``app`` for those (§5.3).
///
/// The policy is declaration metadata shared by every key of a ``CogBox`` and
/// by every context. It controls release only. A changed dependency still
/// reruns the selector under either policy.
public enum AutomaticCogLifetime: Sendable {
  /// Keep every state of this declaration until its context ends.
  ///
  /// The selector runs on first read, and nothing but context teardown releases
  /// the result. A changed dependency still reruns the selector and replaces
  /// the value, so an object that must stay unique should read only cogs that
  /// never change.
  ///
  /// An `app` state also keeps the states it reads. Each key of a box is kept
  /// separately, so use this policy only with a bounded set of keys.
  case app

  /// Release a state once nothing observes it, and compute it again on demand.
  ///
  /// The default. A reaction leases the state, and a UI read pins it.
  ///
  /// - Parameter grace: How long an unobserved state waits before release.
  ///   `nil` uses the context default: 30 seconds in production or the value
  ///   injected by a test.
  case whileObserved(grace: Duration? = nil)

  /// The internal policy a descriptor stores for this public spelling.
  internal var stateLifetime: CogStateLifetime {
    switch self {
    case .app:
      return .app
    case .whileObserved(let grace):
      return .whileObserved(grace: grace)
    }
  }
}
