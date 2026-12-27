# Australian Weather for Apple TV

A SwiftUI weather prototype for tvOS. Eleven sample locations span all eight states and territories. Cairns also supports direct BOM updates for personal use.

## Run the prototype

1. Open `WeatherChecker.xcodeproj` with Xcode 16 or later. Select the **WeatherChecker** scheme and an Apple TV simulator with tvOS 17 or later. For a paired Apple TV, configure your development team and a unique bundle identifier.
2. Choose Product → Run. Use **Change location** to search by name or state abbreviation. Try Richmond in NSW and QLD. Select a town to save it on this device, or press Back to cancel.
3. Choose **Ambient**, press Play/Pause or leave the dashboard idle for a minute. Select, a directional press, Play/Pause or Back returns to the forecast. The app respects the system screen saver and sleep settings.

Run `swift test` from the repository root for the data and display logic. Use Product → Test in Xcode for simulator remote tests. See the [test and pilot log](docs/testing.md) for fixture scenarios and launch arguments.

Select **Cairns, QLD**, then choose **Start BOM updates**. The app fetches once on start, then checks for scheduled forecast and station issues while Cairns is on screen and the app is active. Choose **Pause BOM updates** to stop requests. On wake, the app checks the latest due issue for each feed. If the network is offline it waits for reconnection. Failed or interrupted downloads retry automatically, with at least ten minutes between attempts per feed. Retained readings are marked stale when an update is missed. Updates stay enabled for the current session only. Both modes show “Warnings unavailable”. See the [BOM access review](docs/bom-access.md#cairns-personal-use-pilot).

## First release

- **Glance mode:** Show the selected town, latest available station observation, today's high and low, rain chance when available, and active warnings.
- **Ambient mode:** After inactivity, show a simpler, larger display. A Siri Remote interaction restores the detailed view. Keep active warnings visible in both modes.
- **Location picker:** Search named forecast locations across all states and territories, and remember the last selection. National coverage means the locations published by BOM, not every address or a forecast at any point on a map.

Radar, maps and gridded forecasts for arbitrary coordinates are outside the first release.

## Data and architecture

The planned live app uses only official Bureau of Meteorology (BOM) products. The [BOM access review](docs/bom-access.md) records candidate IDs, issue times, evidence and open reuse questions. The Cairns pilot uses public FTP for personal use. Distribution is outside this pilot.

| Need | Candidate BOM product | App behaviour |
| --- | --- | --- |
| Named-location forecasts | Précis XML packages | Build a national location index from published locations. |
| Current conditions | Station observation products | Show the reporting station and observation time. If a suitable station isn't available, show observations as unavailable. |
| Official warnings | Warning products with published areas | Match warnings to the selected location using the published areas, not the observation station. Distinguish an unavailable feed from no active warnings. |

`Sources/WeatherCore` contains the shared Swift code used by the app and Swift package tests. `Sample.json` is an internal fixture format. A future backend may serve JSON if BOM permits it. The Cairns parsers read bundled fixtures during sample mode and BOM XML during live updates. The prototype has no backend.

## Milestones

See the [MVP delivery plan](docs/mvp-plan.md) for the five milestones, completion criteria and blockers.
