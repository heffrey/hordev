# QA Overlay: Web & Deployed-Runtime Smoke (`ship` mode)

Load in `ship` mode (or whenever verifying web apps, API routes, or seeded
databases). Unit tests mock exactly the boundaries where these break; put what
each check printed in the QA report.

## Step 3a: Deployed-runtime smoke, for every new surface

- **The build that ships, configured as deployed.** Start the production build
  with the port, base URL, and environment the deployment sets, not the dev
  server's. Server code calls shared server logic directly, never its own HTTP
  API (which works in dev and renders empty in a pod).
- **Every new page, loaded once in that runtime.** Confirm the response holds
  real data, not just HTTP 200 — an empty section raises no error.
- **Every new or changed mutation route, as the least-privileged role.** Send
  an empty body `{}` and a body of only unknown fields. Expect a refusal and no
  resource data in the response.
- **Against the schema the runtime reads.** Apply the branch's migrations to
  that database first; a green suite over mocks says nothing about an
  unmigrated table.
- **What could not be run, named as unverified.** A hook, deploy-only
  integration, or external dependency this session cannot execute goes in the
  report as NOT VERIFIED; a syntax or payload check never stands in for it.

## Interactive UI, media, timezone, and reference checks

- **Drive every new interaction and screenshot the resulting state** (not the
  page at rest): click controls from the scroll position they live in and check
  that messages/panels land inside the viewport; submit each new form and verify
  post-success state (closed, reset, data shown); screenshot fixed or sticky
  elements with app-wide floating widgets present.
- **In the medium it ships in.** Inline styles and specificity defeat CSS rules
  that look right. Check print output by rendering it — under Playwright,
  `emulateMedia({ media: "print" })` + screenshot, or `page.pdf()` + screenshot
  (do not depend on poppler or pypdf). If neither can run, report NOT DONE.
- **On real data, in the user's timezone.** Run changed UI against the seeded
  database (including rows with null optional columns), not only fixtures. Check
  pages rendering dates in a browser context west of UTC
  (`"America/Los_Angeles"` or the user's zone) and treat date-only columns
  (`@db.Date`, SQL `DATE`) as UTC days.
- **Against the reference, not a round trip.** Diff literals copied from a
  source document against that document, and check formatted URLs/protocols
  against their RFC/spec rather than decoding them back (e.g., RFC 6068 keeps
  `@` literal in `mailto:`).
