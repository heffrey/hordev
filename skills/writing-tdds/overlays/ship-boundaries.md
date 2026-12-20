# TDD Overlay: Boundary, Route & Time Rules (`ship` mode)

Load in `ship` mode, or in `explore` mode for units whose risky slice is an
external integration, API route, or stateful time-series computation.

## Boundaries, external failures, and routes

- **Cross every boundary in one test.** When a value crosses a serialization,
  encoding, or protocol boundary, include one test carrying it end-to-end as the
  real client produces and real handler consumes it. Unit tests on each side do
  not catch double-decodes or mismatched encodings. Assert a value handed to an
  external API in the shape each call site sends today, read from the code, not
  the shape a new seam returns: a unit expecting a plain string where two calls
  sent a block list was passed by deleting a production cache setting.
- **Shape inputs like the real source.** For stateful or time-based behavior,
  state the input model in one paragraph before Unit 1 (what a sample, span, or
  window means, and what arrives when nothing happens) and build inputs matching
  the real source.
- **A failure is not an empty result.** Every unit calling something external
  needs a test where the call fails and the failure is observable (error,
  status, retry) — never indistinguishable from `[]`.
- **Route units reach the real handler once.** Every route TDD includes:
  1. one unit running the real handler against a scratch database with nothing
     mocked below the route,
  2. a not-found unit for every lookup by ID, and
  3. a wrong-content-type unit for every body parser.
- **Calendar days are local.** Use one named local-date helper, never
  `new Date("YYYY-MM-DD")` or `toISOString().slice(0, 10)` (UTC). Pin both clock
  and timezone in date-dependent tests.
