# Decomposition Overlay: Wave 0 Pre-Flight & Shared Surface Checks

Load whenever Wave 0 writes migrations, contract files, shared UI components,
allowlists/baselines, or touches registries in an existing repo.

## Grep for forced-edit surfaces (Surface 3a)

Before cutting, grep the repo for tests that enumerate routes or pages, and for
user-visible strings, routes, and flag names the spec changes. Every hit must be:

- yours in Wave 0 (pre-registered or updated from the contract),
- owned by exactly one task (named in every affecting task's prompt), or
- listed under `NEEDS FROM ORCHESTRATOR` in each affecting task's prompt.

A flag defaulting to off once broke 7 unit tests, 2 e2e specs, and an inventory
entry outside every task's `OUTPUT` — all predictable from one grep.

## Wave 0 is done when it has run, not when it is written

What you write before dispatch is what every task compiles against, so verify it
before Wave 1 leaves:

- **Apply every new migration to a scratch database.** Never pipe a generator
  through `npx ... > migration.sql` (`npx` echoes its command onto line 1 and
  breaks SQL while unit tests stay green); use the tool's output flag or silent
  mode and inspect the first lines.
- **Run the production build once with contract files in place.** A shared label
  file importing the full ORM client passed typecheck and unit tests while
  breaking the client bundle build.
- **Render every shared UI component once before dispatch.** Mount each wrapper
  or design-system component without app providers, run its accessibility check,
  and fix missing providers or unlabelled controls at the source so parallel
  agents do not invent divergent workarounds.
- **Measure before prescribing a format.** Run violation or coverage checks once
  on real pages before prescribing an allowlist or baseline format (a blind
  per-element allowlist hit 1,278 entries after the track was briefed).
