# Follow Usenet jobs through processing in Transfers

Commit `5c8205d` on `feat/usenet-processing` includes upstream main at `d0f0529`.

A job can finish downloading and still be unpacking or moving files. Transfers keeps these jobs visible when the download queue empties. Queued jobs get a label, and the Processing filter groups jobs that have finished downloading. A percentage appears only when the client supplies stage progress. Processing jobs are read-only.

SABnzbd supplies up to 100 active entries from history. If that read fails the queue stays visible with a warning. NZBGet supplies stages through its existing queue read. The new fields require an updated app and Quai Home. This change leaves completed and failed history, queue priorities and statistics for later.

## Verification

- The NZBGet stage and SABnzbd cache regression failures and the final 147 focused tests are in Backend-tests.txt. These include overlap, separate instances, older clients, unavailable processing data and torrent actions. The full workspace run passed 2,508 tests including the focused tests.
- iOS-tests.txt includes the failing mixed filter test and the passing rerun. The default run skips screenshot scenarios. Two separate runs captured the SwiftUI Transfers view in English and French on iPhone Duo using synthetic data.
- processing-queue.png shows a download, an NZBGet job unpacking and a queued job. processing-only.png shows SABnzbd moving a job after the queue empties. French screenshots have the fr- prefix.
- transfers-silent.png shows a silent qBittorrent opened from its tile. transfers-tiles.png compares the queue and torrent captions. Merged-checks.txt records the earlier upstream merge.
- No live download client was used.

## Reproduce at 5c8205d

1. Run `pnpm check && pnpm test` at the repository root.
2. For the focused run, use `pnpm --filter @quai/cloud exec vitest run test/integrations/sabnzbd.test.ts test/integrations/nzbget.test.ts test/integrations/downloadClients.test.ts test/services.test.ts --reporter=verbose`.
3. Generate the client with `pnpm gen:client`, then run `xcodegen generate` in `apps/ios`. From there run `xcodebuild test -scheme Quai -destination 'platform=iOS Simulator,name=iPhone Duo' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`.
4. For the screenshots, set TEST_RUNNER_QUAI_SCREENSHOTS=every, TEST_RUNNER_QUAI_PREVIEW_URL=http://127.0.0.1:8787 and TEST_RUNNER_QUAI_SCREENSHOTS_DIR to a writable absolute directory. Add `'-only-testing:QuaiTests/AppScreenshots/usenetProcessing()'` and `'-only-testing:QuaiTests/AppScreenshots/usenetTransfers()'` to the test command. Repeat with `-testLanguage fr -testRegion FR` for French. The screenshot test sets up the jobs locally.

The text files contain selected test output with local paths omitted. Workspace.txt includes the focused tests in its totals. The screenshots exercise the interface separately from the backend fixtures.
