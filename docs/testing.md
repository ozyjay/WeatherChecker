# Prototype checks and pilot log

## Reproduce the checks

Run `swift test` for the Swift package. The app target includes the same sources and sample file. Run the WeatherChecker scheme's UI tests on a dedicated Apple TV simulator. Each UI test uses a separate preferences suite so saved live settings cannot trigger a download during fixture tests.

```sh
xcodebuild -project WeatherChecker.xcodeproj -scheme WeatherChecker \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation) (at 1080p)' \
  -parallel-testing-enabled NO test
```

Choose an installed simulator name if different. In Xcode, add optional arguments under Edit Scheme → Run → Arguments.

| Argument | Effect |
| --- | --- |
| `-fast` | Enter ambient after 5 seconds and refresh every 10 seconds. Normally both intervals are 60 seconds. |
| `-simulateReconnect` | Select **Start BOM updates** in a Queensland town. Simulate five seconds offline each time updates become active, then supply labelled sample data without contacting BOM. |
| `-simulateRetry` | Combine with `-simulateReconnect`. Advance the scheduler by ten minutes after each of the first two requests. The second request loses the station reading and the next one recovers automatically. |
| `-offline` | Simulate a cold start without weather. The local picker remains available. |
| `-outage` | Succeed at launch, fail the second update and recover on the third. Combine with `-fast` for a short test. |
| `-townID qld-brisbane` | Override the initial saved ID for a test run. Remove this argument for the persistence check. |

## Queensland fixture pilot

Select **Cairns, QLD** or launch with `-townID qld-cairns`. The bundled XML and JSON use invented values and fixed dates. The simulation shifts the parsed issue and observation ages to each refresh. The parser tests also exercise the original timestamps, including the local date changing before UTC.

The statewide tests use invented XML values and cover discovery, stable IDs, separate Richmond entries, station matching, duplicate and ambiguous metadata, partial updates and relaunch timing. The simulator starts in Brisbane, selects the synthetic Abbot Bay entry, then relaunches twice to check automatic updates and pause persistence. The simulator bypasses the live request delay when using fixtures.

The Swift suite advances the scheduler through seven days of overnight gaps, repeated observation failures and recovery. The simulator checks foreground reconnection, pause across backgrounding, stale data during a failed update and clearing the retry message.

For a separate live check in the personal-use pilot, run this on the Apple TV simulator. It requests both official products once and closes the app at the end. Keep this check out of unattended runs and allow at least ten minutes between live attempts.

```sh
TEST_RUNNER_WEATHERCHECKER_LIVE_BOM=1 xcodebuild \
  -project WeatherChecker.xcodeproj -scheme WeatherChecker \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation) (at 1080p)' \
  -parallel-testing-enabled NO \
  -only-testing:WeatherCheckerUITests/WeatherCheckerUITests/testCairnsLiveBOMSmokeCheck test
```

## Synthetic cases

| Location | Expected behaviour |
| --- | --- |
| Cairns, QLD | Cairns Aero observation, today’s forecast and “Warnings unavailable” in both modes. |
| Brisbane, QLD | Active sample storm warning remains visible in both modes. |
| Richmond, NSW and Richmond, QLD | Separate IDs, unavailable rain chance in NSW and 0% in QLD. |
| Sydney, NSW | Stale station reading with station name and measurement time. |
| Canberra, ACT | No observation, valid 0% rain chance. |
| Darwin, NT | Flood watch and local half-hour time zone. |
| Melbourne, VIC | No warning coverage. Show “Warnings unavailable”. |
| Adelaide, SA | Stale forecast. |
| Hobart, TAS | Forecast unavailable, station reading still visible. |
| Perth, WA | Complete warning coverage and no active warnings. |

Sample ages are relative to each successful refresh. Forecasts apply to the town's local calendar day and become stale after 12 hours. Observations become stale after 30 minutes. A failed refresh marks retained values stale immediately. An all-clear requires a complete, successful update covering every mapped area and less than five minutes old. Preserve known warnings until their expiry or replacement by a complete update for their area. Refresh on reactivation. These limits apply only to fixtures.

## Verification log

27 December 2026 at 22:58 AEST, Queensland live check on macOS. A one-off run of the production fetcher and dashboard logic read both FTP files. All 113 location entries had a forecast for the local day. Of 149 station entries, the app found usable matches for 72 forecast locations. The other 41 had forecasts only. Spot checks included Brisbane, Cairns Aero, Townsville Aero, Richmond Airport, Toowoomba Airport, Mount Isa Aero, Gold Coast Seaway and Mackay. Counts reflect this download and may change. Foundation logged its FTP deprecation warning.

27 December 2026, Queensland build. All 29 Swift tests passed. The tvOS 26.5 Apple TV 4K (3rd generation) simulator at 1080p passed all ten fixture UI tests, including selection of a discovered location and restoration of enabled and paused states after relaunch. The opt-in live simulator check was skipped. The unsigned Release build compiled for the generic tvOS device destination. Physical Apple TV acceptance of this build is pending.

Extended Cairns recovery tests. All 24 Swift package tests passed. On the tvOS 26.5 simulator, both targeted recovery UI tests passed and the opt-in live check displayed the Cairns forecast and Cairns Aero observation. The recovery UI tests used simulated connectivity. Physical sleep and Wi-Fi behaviour remain outside this automated coverage.

27 December 2026, Cairns recovery build. All 23 Swift package tests passed, including a simulated overnight gap, offline wake, interrupted downloads, independent retries and stale readings. All eight UI tests passed on the Apple TV 4K (3rd generation) simulator at 1080p with tvOS 26.5. The new test sent the app to the background and brought it back, then verified that sample updates resumed after a simulated network delay without another button press. These checks used fixtures. Live BOM retrieval, real network changes and physical sleep/wake remain unverified on this build.

27 December 2026, scheduled Cairns build. All 18 Swift package tests passed, including separate forecast and observation timing, skipped slots after simulated wake, local date rollover, and stale data through failure and recovery. The tvOS 26.5 simulator passed a one-off live start and pause check and the existing Cairns sample navigation check. The simulator check fetched both BOM products. Scheduled network recovery and sleep/wake on physical hardware remain pending.

27 December 2026, live Cairns pilot. All 16 Swift package tests passed. The production fetcher parsed both official XML files on macOS. The tvOS 26.5 simulator passed the one-off live refresh check and the existing Cairns sample navigation check. The regular test suite uses fixtures. To repeat the live check, select Cairns and choose **Fetch BOM weather**. Check BOM attribution, the Cairns forecast, the Cairns Aero station and observation time, and “Warnings unavailable”. Physical Apple TV live fetching remains unverified.

27 December 2026. All 15 Swift package tests passed. The Cairns UI test passed on the tvOS 26.5 simulator and verified Cairns Aero attribution and unavailable warnings in glance and ambient modes. The updated Cairns build has yet to be checked on physical Apple TV hardware.

26 December 2026, Apple TV 4K (3rd generation) simulator at 1080p, tvOS 26.5.

- All 11 Swift package tests passed. They cover IDs by jurisdiction, search, local midnight, malformed data, stale readings, warning coverage and expiry, outages, recovery and display transitions.
- Simulator checks passed for a cold start offline, town and warning labels for all eight jurisdictions, remote navigation, automatic ambient entry, warning visibility, focus restoration, saved town after relaunch and two scheduled updates with an outage and recovery.
- The unsigned Release build for the generic tvOS device destination compiled. No signing, installation on physical hardware or distribution was tested.

## Physical Apple TV pilot

The owner confirmed the earlier manual-fetch Cairns build worked. On the scheduled build, the app was still running the next morning and reported updates unavailable. Closing the app, reopening it and starting BOM updates restored the data. Which feed failed, the network state and the exact sleep sequence are unknown.

On the recovery build, the owner returned to the running app after leaving it idle on a physical Apple TV. It showed “Updating” automatically, then “Will retry automatically”. The displayed BOM data appeared newer. This confirms an automatic update attempt on return. The new station timestamp, which feed needed a retry and whether both feeds subsequently succeeded are unverified. The exact sleep state was also unverified.

Repeat the remaining checks on the Queensland build with no simulation arguments. Select Cairns and choose **Start BOM updates**.

1. Watch the station time across two ten-minute publication slots. Check that the dashboard can stay in ambient mode and that “Warnings unavailable” remains visible.
2. Disconnect the Apple TV from Wi-Fi across an observation slot. Expect “Waiting for network” and a stale label beside the retained station reading when due. Reconnect and check that the missed update runs without restarting or toggling updates. If an actual download failed, expect “Will retry automatically” until the [retry is due](bom-access.md#queensland-personal-use-pilot).
3. Leave updates enabled overnight. Wake the Apple TV and return to Cairns. Check the local date, forecast, station time, warnings banner and Siri Remote focus. Confirm that the latest due data refreshes without restarting. Record whether the app resumed or tvOS relaunched it. Both should resume automatically. A fresh launch may show a wait while the ten-minute minimum elapses.
4. Select a discovered Queensland town. Relaunch and confirm the same town and automatic startup. Pause updates, then sleep, wake and relaunch. Confirm that the dashboard stays paused.
5. Compare the town, station name and observation time for Brisbane, Cairns, Richmond and at least one forecast-only location. Switch to Richmond NSW and confirm the sample label. Return to Queensland and check the saved update preference.

Record device model, tvOS version, build, date, tester and observed results. Use controlled samples to exercise warning states. Reconcile national coverage before the national pilot.

| Check | Result |
| --- | --- |
| Search for both Richmond entries, select each with the Siri Remote and check persistence across relaunch. | Pending |
| Check each jurisdiction above, local dates, station attribution, time zones and readability from the couch. | Pending |
| Leave idle, confirm ambient entry, check warning visibility and return with each supported remote action. Verify focus. | Pending |
| Observe at least two scheduled refreshes. Check cached readings and warning status during failure and recovery. | Pending |
| Start offline and verify all three unavailable states. | Pending |
| Allow the screen saver and a sleep/wake cycle. Confirm fresh data, warnings and usable focus on return. | Pending |
| Verify approved product coverage, live failures, attribution and distribution terms. | Pending |

Record and resolve any data accuracy, warning visibility or navigation failures before release.
