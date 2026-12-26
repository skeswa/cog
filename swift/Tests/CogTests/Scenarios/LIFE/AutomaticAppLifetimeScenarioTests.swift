import Cog
import CogTesting
import Testing

/// A stand-in for a service whose identity matters, such as a token refresher.
@MainActor
private final class Service {
  /// The endpoint this instance was built with.
  let endpoint: String

  /// Builds one distinguishable instance.
  init(endpoint: String) {
    self.endpoint = endpoint
  }
}

@MainActor
@Test func `LIFE-16 an app-lifetime automatic cog keeps its value and its inputs`()
  async throws
{
  // The witness proves the grace window really elapsed: it is an ordinary
  // automatic cog peeked at the same moment, and the test continues only once
  // Cog reports releasing it.
  let clock = TestClock()
  let cogs = Cogs.forTesting(clock: clock, whileObservedGrace: .seconds(10))
  var inputRuns = 0
  var serviceRuns = 0
  let endpointCog = Cog<String> { _ in
    inputRuns += 1
    return "live"
  }
  let serviceCog = Cog<Service>(
    { c in
      serviceRuns += 1
      return Service(endpoint: c[endpointCog])
    },
    lifetime: .app
  )
  var witnessRuns = 0
  let witnessCog = Cog<Int> { _ in
    witnessRuns += 1
    return witnessRuns
  }
  #expect(serviceRuns == 0)

  let first = cogs.peek(serviceCog)
  #expect(cogs.peek(witnessCog) == 1)
  let released = MainActorCleanupAcknowledgement()
  cogs.acknowledgeNextAutomaticRelease(with: released)
  try await clock.waitForScheduledSleep()
  #expect(clock.activeSleeperCount == 1)
  clock.advance(by: .seconds(10))
  try await released.wait()

  #expect(cogs.peek(witnessCog) == 2)
  #expect(cogs.peek(serviceCog) === first)
  #expect(cogs.peek(endpointCog) == "live")
  #expect(serviceRuns == 1)
  #expect(inputRuns == 1)
}

@MainActor
@Test func `LIFE-17 an app-lifetime automatic cog still follows its dependencies`() {
  let cogs = Cogs.forTesting()
  let endpointCog = Cog<String>.Manual { "a" }
  let serviceCog = Cog<Service>(
    { c in Service(endpoint: c[endpointCog]) },
    lifetime: .app
  )

  let first = cogs.peek(serviceCog)
  cogs.turn { c in c[endpointCog] = "b" }
  let second = cogs.peek(serviceCog)

  #expect(first !== second)
  #expect(second.endpoint == "b")
}

@MainActor
@Test func `LIFE-18 each key of an app-lifetime automatic box is kept`() async throws {
  let clock = TestClock()
  let cogs = Cogs.forTesting(clock: clock, whileObservedGrace: .seconds(10))
  var runs: [String] = []
  let lengthCogs = CogBox<Int, String>(
    { _, key in
      runs.append(key)
      return key.count
    },
    lifetime: .app
  )
  let briefCogs = CogBox<Int, String>(
    { _, key in key.count },
    equals: { $0 == $1 },
    lifetime: .whileObserved(grace: .seconds(1))
  )

  #expect(cogs.peek(lengthCogs["a"]) == 1)
  #expect(cogs.peek(lengthCogs["bb"]) == 2)
  #expect(cogs.peek(briefCogs["a"]) == 1)
  let released = MainActorCleanupAcknowledgement()
  cogs.acknowledgeNextAutomaticRelease(with: released)
  try await clock.waitForScheduledSleep()
  // The declared one-second grace wins over the ten-second context default.
  clock.advance(by: .seconds(1))
  try await released.wait()

  #expect(cogs.peek(lengthCogs["a"]) == 1)
  #expect(cogs.peek(lengthCogs["bb"]) == 2)
  #expect(runs == ["a", "bb"])
}

@MainActor private let _permanentServiceCog = Cog<Int>({ _ in 7 }, lifetime: .app)

extension CogOps {
  /// Asks Cog to discard a state declared to live as long as its context.
  fileprivate func discardPermanentService() {
    discard(_permanentServiceCog)
  }
}

@Test func `LIFE-19 discarding an app-lifetime automatic cog stops the app`() async {
  let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
    await MainActor.run {
      let cogs = Cogs.forTesting()
      _ = cogs.peek(_permanentServiceCog)
      cogs.discardPermanentService()
    }
  }

  let message = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
  #expect(message.contains("cannot discard"), "stderr was: \(message)")
}
