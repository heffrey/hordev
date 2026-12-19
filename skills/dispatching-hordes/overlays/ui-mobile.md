# Dispatch Overlay: UI & Mobile Tasks

Load when a wave includes web UI, React Native, or mobile screens.

## UI tasks look at their own screen

Typecheck and unit tests cannot see layout. Agent-built screens have shipped
twice with zero-height content, clipped animation, or text wrapping one letter
per line, all green.

- When a task renders UI and the run has a simulator or browser to spare,
  require the agent to render its screen there and attach a screenshot before
  reporting done.
- Name the repo's render and mocking pattern in the prompt so "the test library
  is missing" is not available as a workaround.

## React Native layout prohibitions

Include these in the prompt's closing `DO NOT` lines for React Native screens:

- No `flex: 1` under a parent without a bounded height.
- No unsized centering or `absoluteFill` wrapper.
- No `width: "100%"` under `alignItems: "center"`.
