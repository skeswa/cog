# Changelog

All notable changes to Cog for Swift are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

Cog is in 0.x. A **minor** release may break source compatibility and says so
under a breaking-change heading; fixes and performance work produce patch
releases. Pin each dependency with SwiftPM's **Up to Next Minor** rule.

Kotlin releases through Maven coordinates and is not versioned here.

## [0.9.0](https://github.com/skeswa/cog/compare/0.8.1...0.9.0) (2026-12-26)


### Features

* **swift:** let an automatic cog live as long as its context ([81981aa](https://github.com/skeswa/cog/commit/81981aa3779f243f9c69cc7c204b80ae37cd901e))
* **swift:** retire a context and assemble a new one ([8658c17](https://github.com/skeswa/cog/commit/8658c176bc8c80fd89fe240d6b68d70d12ea5237))


### Bug Fixes

* **swift:** compile the values iterator with Swift 6.4 ([29a9df1](https://github.com/skeswa/cog/commit/29a9df176be4938129ca3c42aec6b43a1b3b1afd))

## [0.8.1](https://github.com/skeswa/cog/compare/0.8.0...0.8.1) (2026-09-09)


### Bug Fixes

* **ci:** run release dispatch jobs after skipped dependencies ([d54d7a2](https://github.com/skeswa/cog/commit/d54d7a2a28846100a3589268578ddefb96133d1d))
* **docs:** apply homepage dark theme on initial load ([7db7315](https://github.com/skeswa/cog/commit/7db7315264ddd7d55d1989198ac011ee4c992d72))

## [0.8.0](https://github.com/skeswa/cog/compare/0.7.0...0.8.0) (2026-09-09)


### ⚠ BREAKING CHANGES

* **swift:** `scope` is now the sole controller API for state-selected work. Existing Boolean gates use `m.scope(gate, ...) { s in ... }`; parameters and closure shape are unchanged. Work that must restart when a session changes should select an optional identity and accept it in the body.

### Features

* **swift:** discard state whose domain lifetime has ended ([13bba74](https://github.com/skeswa/cog/commit/13bba749aa32b98287bb6676490a3883d4bd807d))
* **swift:** reconcile one mechanism scope per identity in a collection ([8309324](https://github.com/skeswa/cog/commit/8309324dee0db9742063e220a368ba98da758677))
* **swift:** use one scope API for Boolean gates and identities ([8309324](https://github.com/skeswa/cog/commit/8309324dee0db9742063e220a368ba98da758677))
* **swift:** revoke a retired mechanism scope's graph access ([8309324](https://github.com/skeswa/cog/commit/8309324dee0db9742063e220a368ba98da758677))

## [0.7.0](https://github.com/skeswa/cog/compare/0.6.1...0.7.0) (2026-09-04)


### Features

* **swift:** name the state file unit a rig and rename files to &lt;Rig&gt;Rig+&lt;Aspect&gt;.swift ([a14135e](https://github.com/skeswa/cog/commit/a14135e11830e48d9951fed98c2094845e25861b))


### Bug Fixes

* **ci:** publish the docs site when DocC is cached ([6d5a579](https://github.com/skeswa/cog/commit/6d5a579d3ae1363ca5aa0df12d92f5137db6d3bf))
* **docs:** keep the display serif from reflowing the hero ([59f7098](https://github.com/skeswa/cog/commit/59f7098e84973442b54d08504ca5d3de234682a3))

## [0.6.1](https://github.com/skeswa/cog/compare/0.6.0...0.6.1) (2026-08-31)


### Bug Fixes

* **docs:** keep both libraries reachable from the shared pages ([9e933e2](https://github.com/skeswa/cog/commit/9e933e2c0cd15063f2ec3ee12db7b5f4a01be9d4))

## [0.6.0](https://github.com/skeswa/cog/compare/0.5.0...0.6.0) (2026-08-29)


### ⚠ BREAKING CHANGES

* **swift:** `Cog<Value>.Manual` and the key-ignoring `CogBox<Value, Key>.Manual` initializers take a `@MainActor` closure instead of a value. `Cog<Int>.Manual(0)` becomes `Cog<Int>.Manual { 0 }`. No deprecated overload is provided. Async `default:` call sites are unchanged.

### Features

* **examples:** add native TodoMVC app ([e64d82e](https://github.com/skeswa/cog/commit/e64d82ebb2dd008982ecb99f10d347e3760b2697))
* **examples:** add Trails navigation example ([54a8cda](https://github.com/skeswa/cog/commit/54a8cda60f77e9b5912d9aa7ac5e23b566509a5b))
* **lint:** add manual-cog-underscore rule ([b208dad](https://github.com/skeswa/cog/commit/b208dad787be3eae51be4b42316f641a0e43d878))
* **lint:** add tracked-binding-adapters rule ([a9f2bff](https://github.com/skeswa/cog/commit/a9f2bfff7417951468aaa5774adfe409777af6e5))
* **swift:** count created generations on ControlledStream ([22ae340](https://github.com/skeswa/cog/commit/22ae340c7945b6656ebd13793d764a97a85cfcda))
* **swift:** produce cog starting values and async defaults per state ([edd1136](https://github.com/skeswa/cog/commit/edd113656bb44d3afd74c09da26746951f04f7f2))
* **swift:** ship the async test harness in CogTesting ([7edd607](https://github.com/skeswa/cog/commit/7edd60719df172b78da50bb09ea6411c10b20445))


### Bug Fixes

* **swift:** prove the probed controller without debug-only seeding ([1b64c4e](https://github.com/skeswa/cog/commit/1b64c4e1102dcef9449aade14ddd00da24dfb371))


### Performance Improvements

* **swift:** borrow descriptor records through the arena walks ([12651b2](https://github.com/skeswa/cog/commit/12651b27d6800c4cdaff4afaed67c9efd86d1552))
* **swift:** cut steady-turn ARC in the turn machinery ([5cca865](https://github.com/skeswa/cog/commit/5cca8651e5dc5a0ba8ddd8e5ba31c37286585fa8))
* **swift:** cut the boundary-sort and turn-name ARC sites ([71ed12f](https://github.com/skeswa/cog/commit/71ed12f5c37b44147fd904bf4d58241ad4fedc22))

## 0.5.0 (2026-08-23)


### ⚠ BREAKING CHANGES

* **swift:** `Cogs.bootstrapApp(mechanisms:)` is now `Cogs.assemble(mechanisms:)`, and `withBootstrappedApp`, `isBootstrappedApp`, and `hasBootstrappedApp` are now `withAssembledCogs`, `isAssembledCogs`, and `hasAssembledCogs`.
* **swift:** ManualCog, AsyncCog, ManualCogBox, AsyncCogBox, CogProjection, and CogBoxProjection are unavailable.
* **swift:** Manual, async, and projection shape types now live under Cog and CogBox.
* Rename the graph mutation primitive from commit to turn; the old spellings are removed.
* Use automatic for non-manual cogs throughout Cog and CogTesting; the old derived spellings are removed.
* Remove Cogs.valueReferenceLayoutName and the retired generic and interned layout selectors from CogTesting.

### Features

* remove the value-reference layout testing selector ([38b30a8](https://github.com/skeswa/cog/commit/38b30a895006360ba01413ffabb18c900be893be))
* rename derived cogs to automatic cogs ([38b30a8](https://github.com/skeswa/cog/commit/38b30a895006360ba01413ffabb18c900be893be))
* rename the graph mutation primitive to turn ([38b30a8](https://github.com/skeswa/cog/commit/38b30a895006360ba01413ffabb18c900be893be))
* **swift:** add the CompactArena package trait ([38b30a8](https://github.com/skeswa/cog/commit/38b30a895006360ba01413ffabb18c900be893be))
* **swift:** nest marked shapes in Cog families ([b61c5ec](https://github.com/skeswa/cog/commit/b61c5eca2f79d792384a5d88959f3ec8cf854433))
* **swift:** remove deprecated shape aliases ([5ce6d70](https://github.com/skeswa/cog/commit/5ce6d70cfb0ef19fb31d024b49b4d891e557caef))
* **swift:** rename bootstrapApp to assemble ([3c13b47](https://github.com/skeswa/cog/commit/3c13b4772c3a6fc1812ad46dc0d8d1e1d8cf261b))


### Bug Fixes

* **lint:** recognize nested Cog shape families ([6ff8ff1](https://github.com/skeswa/cog/commit/6ff8ff1c5b2f4e0a783256bbe3eae3207a737514))


### Performance Improvements

* **swift:** make specialized arena the default ([79211f9](https://github.com/skeswa/cog/commit/79211f95b4404087306c3ca4d03aa81b1ba1fd1c))


### Continuous Integration

* **release:** adopt Release Please and Conventional Commits ([38b30a8](https://github.com/skeswa/cog/commit/38b30a895006360ba01413ffabb18c900be893be))

## [0.4.0] - 2026-08-18

Cog conventions are now executable. The first-party `coglint` binary ships
behind opt-in SwiftPM plugins while the Cog library itself continues to
resolve with no dependencies.

### Breaking

- No intentional source-breaking library change. Existing 0.3.0 declarations,
  async policies, streams, exports, and external Observation tracking retain
  their spellings and semantics.

### Added

- The syntax-only `coglint` CLI with deterministic recursive path discovery,
  exact source locations, explicit production and test target roles, Xcode,
  GitHub, and SARIF reporters, and reason-bearing next-line suppression. The
  opt-in build-tool plugin fails a build on findings; every diagnostic links
  to its rule article and its expected repair.
- Six initial convention rules covering declaration suffixes, passing `Cogs`
  into views, primitive calls outside `CogOps`, initial state outside
  mechanisms, writable source visibility, and multi-read graph helpers.
- `CogLintBuildToolPlugin` for build-time checks and
  `CogLintCommandPlugin` for `swift package coglint`, both backed by a
  checksummed macOS 14 artifact containing native arm64 and x86_64 binaries.
- Permanent DocC articles generated from the same fixture corpus that tests
  every rule, plus a setup guide for the version-matched plugin package.

### Changed

- Lint distribution uses the separately versioned-but-coupled
  `skeswa/coglint-plugins` repository. Keeping its binary target outside Cog's
  root manifest prevents ordinary library consumers from eagerly downloading
  an unused lint artifact or resolving the linter's source dependencies.
- Cog and Weather sources now dogfood the same linter command gated in CI.

## [0.3.0] - 2026-08-17

Async state can now schedule, stream, enter, and leave the Cog graph through
explicit typed boundaries. Version 0.2.0 was intentionally not published: its
only proposed payload was an arena-core replacement, and M6 measurements kept
the simple core as the shipping default.

### Breaking

- No intentional source-breaking change. Existing `.latest` declarations and
  `Work.run` selectors retain their 0.1.0 spellings and semantics.

### Added

- Ordered one-shot async policies. `.queue` runs every selected request in
  FIFO order, `.exhaustLatest` finishes current work and catches up once with
  the newest selection, and `.merged` overlaps runs and publishes in landing
  order. The `LatestPolicy` and `OrderedPolicy` type split makes stream work
  latest-only at compile time.
- `Work.stream`, which publishes each changed element of a selected
  `AsyncSequence` in its own Cog turn. Dependency replacement and state
  release cancel the iterator and reject late elements; natural completion
  preserves the last success, and a current failure retains the last value in
  `CogStatus`.
- `cogs.values(of:buffering:)`, a current-value-first multicast
  `AsyncSequence` for manual, automatic, and async values. Each iterator owns an
  independent graph lease and buffer with `.newest(1)`, `.oldest(n)`, and
  `.unbounded` policies.
- `Reader.track`, in key-path and closure forms, for making properties of an
  external `@Observable` model ordinary selector dependencies. It uses
  continuous `Observations` on 26-era runtimes and a documented one-shot
  re-arm shim on older deployment targets.
- A separate pinned benchmark package covering allocations, propagation,
  boundary notices, value-reference layouts, edge layouts, pinned-key scaling,
  swift-state-graph, and raw Observation, with committed threshold files and a
  live allocation witness.
- A Weather dashboard task that consumes Cog values asynchronously and follows
  the selected city without installing another state owner.

### Changed

- The simple class-state runtime remains the consumer default. The arena core
  and shared linked edge pool remain test- and benchmark-selectable research
  implementations after passing the same public behavior suite but missing
  M6's allocation, ARC, and pinned-key targets.
- Keyed value references keep their public descriptor-and-key identity while
  the selected inline representation avoids a per-reference allocation.

## [0.1.0] - 2026-08-17

The first usable release: declarations, one app-wide runtime, turns, the
SwiftUI boundary, mechanisms, declared lifetimes, and a first async slice.

### Added

- `Cog`, `ManualCog`, and their boxes: declarations that name state without
  creating it, with keyed value references from one declaration, `.readOnly`
  projections, per-declaration equality rules, and explicit or `fileID:line`
  labels.
- One app-wide runtime: `Cogs.bootstrapApp(mechanisms:)`, the `\.cogs`
  SwiftUI environment, tracked UI reads, and one-shot `peek`. A second
  production bootstrap traps in every build.
- Turns: `commit` in a compact single-value form and a `Writer` form, with
  nested commits joining, sibling commits staying separate, and commits during
  a flush queueing in FIFO order.
- Lazy pull with dirty flags, versions, and equality gates, so a read settles
  exactly what it needs and an equal write propagates nothing.
- Cycle detection that names the whole descriptor-and-key path and fails fast.
- A bound on cold first-read nesting. A first read of a never-computed chain
  nests, because a cog's dependencies are known only once its selector has run.
  Past 128 nested computations Cog fails with an error naming the innermost
  links, in debug and release alike, instead of exhausting the stack. Warm
  re-settlement is iterative and stays unbounded by graph depth.
- `Mechanism` and `MechanismController`: bootstrap-only registration of
  reactions, watches, tasks, and state-gated scopes, with
  duplicate-name rejection and write-back that queues a new turn.
- Declared lifetime: `.app` for sources, `whileObserved` with a grace period
  for automatic and async state, and an opt-in `ManualCogLifetime` for ephemeral
  sources.
- Async state: `AsyncCog`, `AsyncCogBox`, total value reads over a declared
  default, the `status` lens, `CogStatus`, `Work`, `.latest`, and
  exact-generation `refresh` returning `CogRefresh`.
- SwiftUI boundary: per-state Observation boundaries created on first UI read,
  notices emitted only when a value actually changes, and UI notices ordered
  before reactions within a turn.
- `CogTesting`: isolated contexts, `TestClock`, debug-only `seed`, the
  synchronous `withBootstrappedApp` fixture, and narrow diagnostic seams.
- Debug history: a bounded log of turns, writes, recomputations, notices, and
  effect runs, with zero cost in release builds.
- DocC documentation and the `swift/Examples/Weather` example app.

[0.4.0]: https://github.com/skeswa/cog/releases/tag/0.4.0
[0.3.0]: https://github.com/skeswa/cog/releases/tag/0.3.0
[0.1.0]: https://github.com/skeswa/cog/releases/tag/0.1.0
