# Download flows and Plex

Tested at `12e16da5be2bb024fc70d3d2f373f9dd9f2de324` on main `1f54243`. Test outputs are selected summaries. The simulator captures show synthetic flows on iPhone Duo and iPhone 17e (small prefix), in English and French. The UI harness is local to this test and uses an in-memory transport. The domain tests exercise separate synthetic Home and Plex fixtures.

## Reproduce

1. Run `pnpm install --frozen-lockfile` and `pnpm check && pnpm test`.
2. Run `pnpm --filter @quai/cloud exec vitest run test/devices.test.ts test/flows/flowStore.test.ts test/flows/engine.test.ts test/integrations/{plex,jellyfin,silo}.test.ts --reporter=verbose` in bash or zsh.
3. Run `pnpm gen:client`. In `apps/ios`, run `xcodegen generate` and `xcodebuild test -scheme Quai -destination 'platform=iOS Simulator,name=iPhone Duo' -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`.
4. On a test flow, use the five triggers in Flow-data.json. Change Ready to watch to also start on Imported and tap Save. Check that the editor explains the duplicate. Leave the draft open, delete the last step and save. Leave the editor and open it again. Check that Imported is the last step.
5. Keep Ready to watch on another test flow. The Plex integration tests cover ID matching, a later page, a repeated page, failures, separate movie and series lookups, episode checks and stopping the watches.

Physical devices, live Plex servers, VoiceOver and APNs delivery were outside this test.

[Flow and Plex data](Flow-data.json) · [Backend](Backend-tests.txt) · [Workspace](Workspace.txt) · [Simulator](iOS-tests.txt)
