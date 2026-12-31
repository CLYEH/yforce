# Property-test example (fast-check)

Use this when a rule must hold for many inputs, not one hand-picked case. Adapt the generator and the assertion; keep `numRuns` high enough to be useful and low enough to stay cheap in the agent loop.

Source pattern: Ben Holmes, [It's time to fix your agent's verification loop](https://x.com/BHolmesDev/status/2138010573598032078). Library: [fast-check](https://fast-check.dev/).

```typescript
import fc from "fast-check";
import { describe, it } from "vitest";

const literal = fc.string({
  unit: fc.constantFrom("a", "b", " ", "é", "📝", "*", "_", "~", "`", "[", "]", "(", ")", "#", "!"),
  minLength: 1,
  maxLength: 40,
});

describe("Markdown serialization properties", () => {
  it("preserves literal punctuation as text across a round trip", () => {
    fc.assert(
      fc.property(
        literal.map((v) => v.trim()).filter(Boolean),
        (value) => {
          expectInlineRoundTrip([text(value)]);
        },
      ),
      { numRuns: 5_000 },
    );
  });
});
```

`expectInlineRoundTrip` and `text` stand in for the project's serializer helpers. Replace them with the real functions under test.

## Same idea in other stacks

- Python: [Hypothesis](https://hypothesis.readthedocs.io/) `@given(...)` on a pytest test.
- Go: `func FuzzRoundTrip(f *testing.F)` with `f.Add` seeds and `f.Fuzz`. See [Go fuzzing](https://go.dev/doc/security/fuzz/).
- Swift: a generator plus a loop, or SwiftCheck if the project already uses it.

A property test is only as good as the rule, the generator, and the run count. If it finds a counterexample, keep that input as a regression test.
