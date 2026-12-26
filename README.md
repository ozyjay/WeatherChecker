# Australian Weather for Apple TV

A SwiftUI app for tvOS that shows official Bureau of Meteorology (BOM) weather for named locations across Australia. This repository is at the planning stage; live feeds and their reuse terms have not been verified.

## First release

- **Glance mode:** Show the selected town, latest available station observation, today's high and low, rain chance when available, and active warnings.
- **Ambient mode:** After inactivity, show a simpler, larger display. A Siri Remote interaction restores the detailed view. Keep active warnings visible in both modes.
- **Location picker:** Search named forecast locations across all states and territories, and remember the last selection. National coverage means the locations published by BOM, not every address or a forecast at any point on a map.

Radar, maps and gridded forecasts for arbitrary coordinates are outside the first release.

## Data and architecture

Start with the [BOM data feed catalogue](https://www.bom.gov.au/catalogue/data-feeds.shtml) and [BOM copyright and usage terms](https://www.bom.gov.au/copyright/). Confirm the exact products and access arrangements before wiring up live ingestion. A feed that needs no API key may still restrict automated downloads, caching or redistribution.

| Need | Candidate BOM product | App behaviour |
| --- | --- | --- |
| Named-location forecasts | State and territory XML location forecast products | Build a national location index from published locations. |
| Current conditions | Station observation products | Show the reporting station and observation time. If a suitable station isn't available, show observations as unavailable. |
| Official warnings | Warning products with published areas | Match warnings to the selected location using the published areas, not the observation station. Distinguish an unavailable feed from no active warnings. |

If the selected terms permit it, use a small backend to ingest the feeds and serve a consistent JSON response to the app. Keep timestamps and source identifiers available for attribution and freshness checks. On the TV, label stale values rather than silently presenting them as current.

## Milestones

See the [MVP delivery plan](docs/mvp-plan.md) for the five milestones, completion criteria and blockers.
