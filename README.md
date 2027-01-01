# Usenet job history in Transfers

Tested at `cde8bd268cdf39f361040bb17a84fed6b3c2f77b` on top of v3.63.0 (`1f54243`, including #625). The public files include selected test results, synthetic test data and simulator captures. No live download client was used.

## Test coverage

- The queue shows History next to Sort. History has one result filter. The navigation test pushes History and pops back to Transfers.
- Search covers all results before displaying 25 at a time. The tests cover 30 names, tied dates, the same job ID on two instances, a silent client with no matches, 252 NZBGet records, 251 tied timestamps at the 250-job limit, malformed SABnzbd metadata, reopening after one second and a processing job leaving for History.
- A client that answers with no jobs is distinct from one that does not answer. Both silent clients are named together. A response arriving after disconnect is discarded.
- SABnzbd returns completed and failed history. NZBGet success and failure records are included. Warnings, deleted records, unknown result families, missing names and names containing HTTP(S) addresses are excluded. Unknown failures stay failed. History has no progress controls or actions.
- The simulator tests start with History open through the Transfers navigation destination. The stack and pop are tested programmatically. Physical taps, scrolling, swipe gestures and VoiceOver were not automated. The existing four-option French queue control abbreviates Téléchargement.

## Reproduce

1. Run `pnpm install --frozen-lockfile`, `pnpm check && pnpm test` and `pnpm gen:openapi`.
2. Run `pnpm --filter @quai/cloud exec vitest run test/services.test.ts test/integrations/sabnzbd.test.ts test/integrations/nzbget.test.ts test/integrations/downloadClients.test.ts --reporter=verbose`.
3. Generate the app client with `pnpm gen:client`. In `apps/ios`, run `xcodegen generate` then `xcodebuild test -scheme Quai -destination 'platform=iOS Simulator,name=iPhone Duo' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`.
4. Start `pnpm --filter @quai/cloud preview` at the repository root. Set TEST_RUNNER_QUAI_PREVIEW_URL to the local preview address, TEST_RUNNER_QUAI_SCREENSHOTS to every and TEST_RUNNER_QUAI_SCREENSHOTS_DIR to a writable absolute directory. Repeat step 3's test with `'-only-testing:QuaiTests/AppScreenshots/usenetHistory()'`, `'-only-testing:QuaiTests/AppScreenshots/usenetTransfers()'` and `'-only-testing:QuaiTests/AppScreenshots/usenetProcessing()'`. Repeat with `-testLanguage fr -testRegion FR` for French. Files starting with 17e- are from iPhone 17e.

[History input](History-data.json) · [All focused tests](Backend-tests.txt) · [Workspace](Workspace.txt) · [Simulator](iOS-tests.txt)
