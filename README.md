# Usenet job priority in Transfers

Tested at `40ceead8feb332eb69b89a7d30f3de912ed895e0` against main `1f54243`. All queues are synthetic. No real download clients or physical devices were used.

## Results

- The workspace passed 2,519 tests. The 171 focused tests include both Usenet clients, qBittorrent, instance scoping and the Transfers API. The qBittorrent regression failed before the fix.
- The default iOS run passed 836 tests and skipped 50 requiring the preview server. Three screenshot tests then passed on iPhone Duo and iPhone 17e in English and French, producing 44 images. Files starting with 17e- are from iPhone 17e.
- A temporary local XCUITest harness launched the same Transfers view and connection code with an in-memory transport in a separate app copy. It checked the job, instance and previous priority on a write and supplied the updated queue on the next read. Both language runs passed. These 12 action, choice and result captures come from iPhone Duo. The harness is outside the PR.
- The two menu sequences show Northern Lights moving from Normal to High and Winter Sun moving from Very low to Very high while paused. The existing French queue picker shortens Téléchargement. VoiceOver and physical device behavior remain unverified.

## Reproduce

1. Run `pnpm install --frozen-lockfile`, `pnpm check && pnpm test` and `pnpm gen:openapi`.
2. Run `pnpm --filter @quai/cloud exec vitest run test/services.test.ts test/integrations/{qbittorrent,sabnzbd,nzbget,downloadClients}.test.ts --reporter=verbose` in bash or zsh.
3. Run `pnpm gen:client`. In `apps/ios`, run `xcodegen generate` and `xcodebuild test -scheme Quai -destination 'platform=iOS Simulator,name=iPhone Duo' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`.
4. Start `pnpm --filter @quai/cloud preview` at the repository root. Set TEST_RUNNER_QUAI_PREVIEW_URL to the local preview address, TEST_RUNNER_QUAI_SCREENSHOTS to every and TEST_RUNNER_QUAI_SCREENSHOTS_DIR to a writable absolute directory. Repeat the simulator test with `'-only-testing:QuaiTests/AppScreenshots/jobPriority()'`, `'-only-testing:QuaiTests/AppScreenshots/usenetTransfers()'` and `'-only-testing:QuaiTests/AppScreenshots/usenetProcessing()'`. Repeat with `-testLanguage fr -testRegion FR` for French.
5. To check the menus manually in a test queue, long-press an eligible job, expand Priority and check the selected level. Choose a different level and confirm that the refreshed row shows it. Return to Normal to clear the caption. Check that a torrent or unpacking job offers no priority control.

[Fixture data](Priority-data.json) · [Focused tests](Backend-tests.txt) · [Workspace](Workspace.txt) · [Simulator](iOS-tests.txt)
