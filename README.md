# Australian Weather for Apple TV

A SwiftUI weather prototype for tvOS. Eleven sample locations span all eight states and territories. Queensland supports direct BOM updates for personal use.

## Run the prototype

1. Open `WeatherChecker.xcodeproj` with Xcode 16 or later. Select the **WeatherChecker** scheme and an Apple TV simulator with tvOS 17 or later. For a paired Apple TV, configure your development team and a unique bundle identifier.
2. Choose Product → Run. Use **Change location** to search by name or state abbreviation. Try Richmond in NSW and QLD. Select a town to save it on this device, or press Back to cancel.
3. Choose **Ambient**, press Play/Pause or leave the dashboard idle for a minute. Select, a directional press, Play/Pause or Back returns to the forecast. The app respects the system screen saver and sleep settings.

Run `swift test` from the repository root for the data and display logic. Use Product → Test in Xcode for simulator remote tests. See the [test and pilot log](docs/testing.md) for fixture scenarios and launch arguments.

## Live Queensland weather

1. Select Brisbane, Cairns or Richmond in QLD and choose **Start BOM updates**. The app downloads the Queensland forecast and observation files once for the whole state.
2. After the first successful forecast download, open **Change location** and search for a Queensland town. Switching towns uses the same downloads. The app shows a station name and observation time where it can match a station. Some locations have a forecast only. Live warnings are unavailable.
3. The app remembers the selected town and whether updates are enabled. **Pause BOM updates** also lasts across launches. Other states and territories show labelled samples. Returning to Queensland resumes the saved setting.

Updates run while a Queensland dashboard is visible and active. On wake the app checks the latest due issue for each feed, waits for connectivity and retries failed downloads. It marks retained values stale after missed updates. Weather data stays in memory. If the app restarts within ten minutes of a request, it shows the wait until the next allowed attempt. See the [BOM access review](docs/bom-access.md#queensland-personal-use-pilot).

## First release

- **Glance mode:** Show the selected town, latest available station observation, today's high and low, rain chance when available, and active warnings.
- **Ambient mode:** After inactivity, show a simpler, larger display. A Siri Remote interaction restores the detailed view. Keep active warnings visible in both modes.
- **Location picker:** Search named forecast locations across all states and territories, and remember the last selection. National coverage means the locations published by BOM, not every address or a forecast at any point on a map.

Radar, maps and gridded forecasts for arbitrary coordinates are outside the first release.

## Data and architecture

The planned live app uses only official Bureau of Meteorology (BOM) products. The [BOM access review](docs/bom-access.md) records candidate IDs, issue times, evidence and open reuse questions. The Queensland pilot uses public FTP for personal use. Distribution is outside this pilot.

| Need | Candidate BOM product | App behaviour |
| --- | --- | --- |
| Named-location forecasts | Précis XML packages | Build a national location index from published locations. |
| Current conditions | Station observation products | Show the reporting station and observation time. If a suitable station isn't available, show observations as unavailable. |
| Official warnings | Warning products with published areas | Match warnings to the selected location using the published areas, not the observation station. Distinguish an unavailable feed from no active warnings. |

`Sources/WeatherCore` contains the shared Swift code used by the app and Swift package tests. `Sample.json` is an internal fixture format. A future backend may serve JSON if BOM permits it. The Queensland parsers index forecast areas and station reports independently. The sample mode uses bundled fixtures. The prototype has no backend.

## Milestones

See the [MVP delivery plan](docs/mvp-plan.md) for the five milestones, completion criteria and blockers.
