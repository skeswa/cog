// The app-wide production install guard. It enforces singular app state but
// intentionally exposes no service-locator accessor; tests and previews do not
// enter this registry.

// MARK: - Installing the app's context

extension Cogs {
  /// The app's context, once assembly has installed it.
  ///
  /// MainActor isolation makes access serialized without a lock. The strong
  /// reference keeps the authoritative production graph alive for the process
  /// after assembly, independently of scene recreation.
  private static var installedContext: Cogs?

  /// Creates the app's one context, installs it for the whole process, and
  /// operates its mechanisms.
  ///
  /// Call this once, at launch, from the app's entry point, listing every
  /// mechanism the app runs, and share the context it returns with every
  /// scene:
  ///
  /// ```swift
  /// @main
  /// struct WeatherApp: App {
  ///   @State private var cogs: Cogs
  ///
  ///   init() {
  ///     let cogs = Cogs.assemble(mechanisms: [
  ///       WeatherMechanism(notifier: .live),
  ///     ])
  ///     _cogs = State(initialValue: cogs)
  ///   }
  ///
  ///   var body: some Scene {
  ///     WindowGroup { RootView().cogEnvironment(cogs) }
  ///   }
  /// }
  /// ```
  ///
  /// Each mechanism's `operate` runs in array order. Its writes settle before
  /// this method returns. Assembly leaves every mechanism live, with no later
  /// install step. Two mechanisms with the same name fail in every build.
  ///
  /// Keep the returned context at the app entry point. Use it there to
  /// install the SwiftUI environment above every scene. Every descendant view
  /// that interacts with Cog resolves `\.cogs` itself; never accept or
  /// forward the runtime through view initializers. There is no static
  /// accessor, so non-view composition and isolated test harnesses keep
  /// receiving their context explicitly.
  ///
  /// The context is MainActor-confined, uses a continuous production clock,
  /// and gives declarations without explicit lifetime grace a 30-second
  /// `whileObserved` default. Beyond operating the listed mechanisms,
  /// assembly creates no individual Cog state; the graph remains lazy until
  /// value references are used.
  ///
  /// A second call traps in every build. To start over with an empty context, as
  /// at sign-out, call ``reassemble(retiring:mechanisms:)``. Tests and previews use
  /// `Cogs.forTesting(seeding:mechanisms:)`.
  ///
  /// - Parameter mechanisms: Every mechanism this app runs, in the order
  ///   their registrations should hold.
  /// - Returns: The newly installed, process-authoritative app context. Keep
  ///   this exact reference at the app root rather than assembling again.
  @discardableResult
  public static func assemble(mechanisms: [any Mechanism] = []) -> Cogs {
    let cogs = Cogs(
      clock: ContinuousClock(),
      defaultWhileObservedGrace: .seconds(30)
    )
    installAsContext(cogs)
    cogs.operateMechanisms(mechanisms)
    return cogs
  }

  /// Ends the app's context and assembles a new, empty one in its place.
  ///
  /// Use this when the app must forget everything at once, as at sign-out. It is
  /// like quitting and reopening the app: every state starts over, and nothing
  /// has to know how to reset itself.
  ///
  /// ```swift
  /// func startNewSession() {
  ///   cogs = Cogs.reassemble(retiring: cogs, mechanisms: sessionMechanisms())
  /// }
  /// ```
  ///
  /// The old context stops before the new one starts, even if an op waiting on
  /// the network still holds it:
  ///
  /// - Its mechanisms' reactions end, and their tasks are cancelled. So are its
  ///   async cogs' tasks. Cancelling is a request: work that ignores it keeps
  ///   running, but its result is dropped.
  /// - Later writes and discards do nothing, and `turn` bodies never run.
  /// - Reads return the last value and start no async work.
  /// - ``refresh(_:)`` returns a handle that has already resolved to
  ///   ``CogRefresh/Outcome/released``, and value streams finish.
  ///
  /// Cog cannot stop what an op does outside the graph. An op that writes a file
  /// after an `await` still writes it, so give each session its own storage, or
  /// close the old session's storage first.
  ///
  /// Store the result where ``SwiftUICore/View/cogEnvironment(_:)`` reads it, so
  /// every view moves to the new context. Views keep their own `@State`; change
  /// the root view's `id` to reset that too.
  ///
  /// Call this between turns, from the app's root. Calling it inside a turn, a
  /// reaction, or an automatic computation traps. So does passing a context that
  /// is not the installed one, such as one already retired.
  ///
  /// - Parameters:
  ///   - retired: The installed context, returned by ``assemble(mechanisms:)`` or
  ///     by an earlier call to this method.
  ///   - mechanisms: Every mechanism the new context runs, in order.
  /// - Returns: The newly installed context. Use it in place of the old one.
  public static func reassemble(
    retiring retired: Cogs,
    mechanisms: [any Mechanism] = []
  ) -> Cogs {
    guard installedContext === retired else {
      fatalError(
        """
        Cog cannot reassemble: the context passed to \
        `Cogs.reassemble(retiring:mechanisms:)` is not the app's installed \
        context. Pass the one that `Cogs.assemble(mechanisms:)` or the latest \
        `reassemble` returned. A context can be retired only once.
        """
      )
    }
    retired.retire()
    installedContext = nil
    return assemble(mechanisms: mechanisms)
  }

  /// The app's context, or `nil` when nothing has assembled one.
  ///
  /// Package access is only for the `CogTesting` assembly fixture to verify
  /// installation identity without making production code depend on global
  /// lookup.
  package static var installedCogs: Cogs? {
    installedContext
  }

  /// Registers `cogs` as the app's context, trapping if one is already
  /// installed.
  ///
  /// Every production install goes through this guard. A second graph would
  /// split the app's state, so the guard runs in debug and release builds.
  ///
  /// `fatalError` preserves its message under `-O`;
  /// `preconditionFailure` does not.
  private static func installAsContext(_ cogs: Cogs) {
    guard installedContext == nil else {
      fatalError(
        """
        Cog is already assembled. `Cogs.assemble(mechanisms:)` \
        installs the app's one context and runs exactly once, at launch; a \
        second install would leave this process holding two graphs, with the \
        app's state split between them. Keep the context the first call \
        returned — its mechanisms are already live — and inject it above \
        every scene rather than assembling again. To start over, as at \
        sign-out, call `Cogs.reassemble(retiring:mechanisms:)`. Tests and previews are \
        separate app runtimes; give each its own isolated context by calling \
        `Cogs.forTesting(seeding:mechanisms:)` from the \
        `CogTesting` product, or, when the app install itself is the subject, \
        `Cogs.withAssembledCogs { }` — which is not re-entrant, so do \
        not nest it.
        """
      )
    }
    installedContext = cogs
  }

  /// Forgets the app's context, leaving the process as it was before
  /// assembly.
  ///
  /// Used by `CogTesting` to restore the process after a scoped assembly test.
  /// This drops the registry's strong reference; normal context deinitialization
  /// then cancels graph-owned work and breaks dependency chains when no other
  /// references remain. Shipping apps cannot call it.
  package static func uninstallCogs() {
    installedContext = nil
  }
}
