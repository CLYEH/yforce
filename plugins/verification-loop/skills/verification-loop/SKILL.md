---
name: verification-loop
description: Use when agent-written code cannot be trusted at review time, tests are slow or noisy, or you are setting up or auditing a repository's verification for coding agents.
---

# Verification loop

Agents copy the checks they see and re-run them every turn. Make those checks lean, fast, and robust enough that a passing run is evidence, not a ritual. Work cheapest wins first. Measure before changing anything, and again after each step.

Credit: Ben Holmes (Warp), [It's time to fix your agent's verification loop](https://x.com/BHolmesDev/status/2138010573598032078).

## 0. Baseline

Record wall time and counts for the commands agents actually run: lint/format, unit/integration, E2E, and CI. Note languages and runners (`package.json`, `pyproject.toml`, `go.mod`, `Package.swift`, CI workflows). Do not start deleting or migrating until this baseline exists.

## 1. Lean — prune, then cover real flows

Audit the suite the way a reviewer would. Agents will mimic whatever remains.

**Delete** a test when any of these is true:

- It asserts implementation details: private helpers, exact HTML/CSS, snapshots stitched to markup, call order, or CSS/class regexes. Keep a test only if a user-visible or API-visible behavior would break.
- Its mocks do not mirror production. Global stubs, hand-rolled page renderers, and invented integration layers that never hit the real UI, process, or network boundary are noise. Replace critical flows with real E2E instead of polishing the mock.
- It covers a surface the team has not agreed to test (internal playgrounds, brand sandboxes, generated admin tools) and the runtime cost is not justified.

**Keep** tests that lock agreed behavior: public APIs, pricing/signup/checkout, auth, data loss, and regressions that already escaped.

**Add** real E2E for critical funnels only after the weeds are gone. Prefer Playwright for web. Equivalents: pytest + Playwright/httpx for Python services, `go test` plus a browser driver or HTTP contract tests for Go, XCUITest for Swift UI. One short E2E that drives the real app beats a pile of mocked "integration" tests.

Do not add tests for domains nobody asked to protect.

## 2. Fast — make every agent turn cheap

Apply in this order. Re-measure after each change.

1. **Cache the linter.** If ESLint is in use and `--cache` is off, turn it on. Repeat runs should drop from tens of seconds to a couple of seconds.
2. **Move slow JS runners.** Jest → Vitest when the suite is JavaScript/TypeScript and the migration is mechanical. For Python, prefer pytest with `-q` and existing cache plugins already in the repo; do not invent a new runner. For Go, `go test` is already the runner — speed comes from fewer packages and `-count=1` only when cache hiding is the problem. For Swift, keep `swift test` / `xcodebuild test` and cut scheme scope before inventing harnesses.
3. **Offload lint to a faster engine** when the repo is JS/TS: Oxlint as the ESLint-compatible fast path, or Biome when lint and format can move together. Keep ESLint for rules those tools do not cover (React Compiler, Tailwind, custom plugins). Hybrid is a valid end state.
4. **Shard CI** only after local commands are already lean. Parallelize cheap unit jobs first; native E2E and iOS/UI tests shard poorly. Have the agent try a small set of shard counts, pick the one that minimizes wall time without exploding cost, and keep that baseline.

Skip a step when the measured win is under a few seconds and the change would churn unrelated config.

## 3. Robust — close gaps discrete tests miss

Do this only after lean and fast. Passing unit tests are not merge evidence.

**QA agent.** Give a computer-use agent a predictable environment and the same flows a person would click.

- Pre-merge: mock environment (local-dev style). Auth and third parties stubbed. Require screenshots or a recording on the PR. Enough to check UI and business logic.
- Post-merge: run against staging with real login and test-mode payments. If it finds a show-stopper, it may open a revert PR before production.
- Simple surfaces (marketing sites) can keep all of this pre-merge.
- Isolate agent accounts. Never point the agent at production data.

**Property tests** when a function or protocol has a rule that must hold for many inputs (serializers, parsers, money, IDs, round-trips). Use fast-check (JS/TS), Hypothesis (Python), Go fuzzing (`testing.F`), or SwiftCheck / a small custom generator. Start with one property on a critical pure function. See [references/fast-check-example.md](references/fast-check-example.md).

**Model checking** is worth it only when all of these hold:

- The bug class is concurrency, sync, retries, or distributed ordering.
- A silent wrong state would be expensive (lost writes, double spend, split brain).
- You can name 2–3 actors and a handful of actions. Under the small-scope hypothesis, most such bugs appear with 2–3 clients.
- Someone will keep the model aligned with the code. A drifted TLA+ spec is worse than none.

Otherwise skip TLA+. Use the template in [references/tla-sync-spec.md](references/tla-sync-spec.md).

**Watch list only:** Bend, Rattle, and similar proof languages. Do not migrate a production repo to them as part of this skill. Note them in the report if the team asked about formally verified languages.

## Decision rules

| Situation | Action |
|---|---|
| Test fails on a rename that users cannot see | Delete or rewrite against behavior |
| Mock never exercises the real UI/process | Replace the critical path with E2E; delete the mock suite |
| Surface is internal and unpromised | Delete the tests unless an owner asks to keep them |
| Lint repeat run > ~10s and cache is off | Enable cache before any rewrite |
| Jest suite is slow and mostly unit tests | Migrate to Vitest if the move is mechanical |
| CI is slow after local checks are fast | Shard unit jobs; leave heavy E2E alone first |
| Merge still feels unsafe after green tests | Add QA agent evidence, then one property test |
| Race/sync logic on a critical path | Small-scope TLA+ model |
| Team asks to rewrite in Bend/Rattle | Watch list only |

## Output report

End with this report. Fill every field; use `n/a` when a step was skipped and say why.

```markdown
# Verification loop report

## Baseline
- Lint: <command> — <time>
- Tests: <command> — <time>, <count> tests
- E2E: <command or none> — <time>
- CI wall time: <time>

## After
- Lint: <time> (cache cold / warm)
- Tests: <time>, <count> tests
- E2E: <time>
- CI wall time: <time>

## Tests removed
- <path or suite> — <reason: coupled / mock / out of scope>

## Tests added
- <path or suite> — <behavior covered>

## Speed changes
- <change> — <before> → <after>

## Gaps found
- <gap> — <QA / property / TLA+ / still open>

## Watch list
- Bend / Rattle: not adopted. <note or n/a>
```
