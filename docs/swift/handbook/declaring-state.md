---
description: "Naming declarations, the underscore-and-projection pattern, and choosing manual, automatic, async, or keyed state."
---

# Declaring state

A declaration is a fixed name and recipe. The runtime creates the mutable
state behind it the first time something uses it. This chapter covers how to
name declarations, which shape to pick, and the underscore-and-projection
pattern that controls who can write.

## Name by shape

Every keyless value reference ends in `Cog`. Every keyed box ends in plural
`Cogs`. This is true for manual, automatic, async, and read-only projection
declarations alike — the suffix says "this is a graph reference," not which
shape it is. Narrower qualifiers go before the suffix:

```swift
let temperatureCog: Cog<Int>                       // keyless value
let weatherForecastCogs: CogBox<WeatherReading?, ZipCode>  // keyed box
let weatherServiceLoaderCog: …                     // qualifier before suffix
```

The app runtime itself stays the ordinary local `cogs`. Values read from the
graph get normal domain names with no suffix at all
([Reading state](./reading-state.md)). The payoff: a name tells you at a
glance which side of the graph boundary it lives on.

## Underscore the source; project the clean name

Every manual declaration starts with an underscore, whether or not it is
published. When the state is published, the `.readOnly` projection takes the
source's exact name without the underscore. The clean name is the one the
rest of the app reads:

```swift
/// The selected tab.
private let _selectedTabCog = Cog<TrailTab>.Manual { .explore }

/// Read-only selected tab.
let selectedTabCog = _selectedTabCog.readOnly
```

Why this shape:

- Only code in the declaring file can write `_selectedTabCog`. Everything
  else — views, other rigs, mechanisms — reads the projection and
  mutates through the file's named operations
  ([Writing state](./writing-state.md)).
- The underscore makes a write site easy to spot: a `turn` body touching
  `_something` is touching a source.

Two spelling rules. Write file-scope declarations as `private`, not
`fileprivate`, because swift-format rewrites file-scoped `fileprivate` to
`private`. And do not bring back the retired `Source` qualifier
(`temperatureSourceCog`). `coglint`'s `manual-cog-underscore` rule enforces
both halves of this pattern.

## Initial values are closures

A manual starting value is a closure, not a bare value:
`Cog<Int>.Manual { 0 }`. Cog calls the closure once per state. That way two
runtimes, two keys of a box, and a `whileObserved` state recreated after
release never share one object. This matters most for reference types and
costs nothing for value types, so the rule is uniform.

## When a write counts as a change

Cog compares each new value with the old one, and an equal value updates nobody.
[`Equatable`](https://developer.apple.com/documentation/swift/equatable) types
use `==` by default; a new value of any other type always counts as a change. Pass `equals:` for your own rule, and write it as a closure:

```swift
private let _nicknameCog = Cog<String?>.Manual({ nil }, equals: { $0 == $1 })
```

Do not pass a bare operator, as in `equals: ==`, for an optional value. Swift 6.4
builds it into code that crashes when one side is `nil`. The default rule is safe.

## Choosing a shape

**Manual** (`Cog<T>.Manual`, `CogBox<T, K>.Manual`) — a fact that something
outside the graph decides: a user choice, a navigation position, a received
record.

**Automatic** (`Cog<T> { c in … }`, `CogBox<T, K> { c, key in … }`) — a fact
fully determined by other graph state. It is cached, recomputes only when a
dependency changes, and is equality-gated:

```swift
/// Number of bookmarks, equality-gated for the Saved tab badge.
let savedTrailCountCog = Cog<Int> { c in
  let savedTrailIDs = c[savedTrailIDsCog]
  return savedTrailIDs.count
}
```

Prefer a _keyed_ automatic box when each consumer cares about one slice.
Every Trails row reads `isTrailSavedCogs[trailID]`, so toggling one bookmark
updates one row, not the whole list.

If a value is genuinely derived, declare it automatic. Do not compute it
inline in several views, and do not bundle several reads into a struct to
imitate one ([Reading state](./reading-state.md)).

**Async** (`Cog<T>.Async`, `CogBox<T, K>.Async`) — a fact that arrives from
outside the process. The declaration has a required `default:`. It selects
its dependencies synchronously, then returns work that runs away from the
MainActor:

```swift
let weatherForecastCogs = CogBox<WeatherReading?, ZipCode>.Async(default: nil) { c, zip in
  let weatherService = c[weatherServiceCog]
  return .run { @concurrent in
    try await weatherService.forecast(for: zip)
  }
}
```

A normal read of an async value always returns something: the last accepted
success, or the default before one exists. Loading and failure stay explicit
in `CogStatus`, read through the opt-in `status` lens. `.latest` is the
default concurrency policy; `.queue` runs requests in order;
`.exhaustLatest` finishes current work and then catches up once. The full
model is [core design §4](../design/exploration.md).

**Projection** (`.readOnly`) — the published face of a manual source, as
above.

## Lifetime

Manual state lives for the whole app by default. Unused automatic and async
state may expire after a grace period.

For a temporary manual value, such as a screen's unfinished note, use
`lifetime: .whileObserved(resetToInitial: true)`. This lets Cog release the
value when it is unused. A later read starts over at the declared initial value.
Choose this only when forgetting the old value is okay.

For an automatic value that must stay the same object, use `lifetime: .app`. A
service is the usual case. By default, Cog may release an unused service and
build a second one later. That is harmless for a service that remembers
nothing, and a bug for one that tracks a request in progress:

```swift
/// The app's one token refresher. It must not be built twice.
let tokenRefresherCog = Cog<TokenRefresher>(
  { c in
    let credentialStore = c[credentialStoreCog]
    return TokenRefresher(store: credentialStore)
  },
  lifetime: .app
)
```

Cog still builds a new one if a cog it reads changes, so such a service should
read only cogs that never change.

There is one catch: after a SwiftUI view reads a value, Cog cannot tell when
the last view stops reading it. That value stays in memory even with
`whileObserved`. When the screen closes and the app no longer needs its
values, its closing op can call
[`discard`](./writing-state.md#discard-release-state-you-no-longer-need).
Ending a [`scope`](./side-effects.md#scopes-start-and-stop-work-with-state)
stops its work; it does not discard its state.

## Where declarations live

Declarations are file-scope `let`s in the rig's `+Cogs.swift` file
([Structuring an app](./app-structure.md)). The target's MainActor default
isolation puts them on the same actor as the graph. The value types they
manage live in the rig's `+Model.swift`.
