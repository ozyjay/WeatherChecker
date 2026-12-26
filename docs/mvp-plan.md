# MVP delivery plan

The MVP covers BOM-published named forecast locations nationwide. Radar, maps and forecasts for arbitrary points are out of scope. Use only documented Bureau of Meteorology (BOM) weather products.

Start milestones 1 and 2 in parallel. Confirming BOM access and reuse blocks live ingestion, not the sample-data prototype.

## 1. Test the TV experience

- **Status:** Not started.
- **Deliverables:** SwiftUI glance and ambient views with clearly labelled synthetic data, plus a searchable town picker that remembers the last selection.
- **Done when:** On Apple TV, you can select a town with the Siri Remote, read the forecast from the couch and return from ambient mode with a remote press. Active warnings stay visible in both modes.
- **Blockers:** None known; live BOM access is not needed.

## 2. Confirm BOM access and reuse

- **Status:** Not started; live access and reuse terms are unverified.
- **Deliverables:** Decide whether the MVP is for personal use or App Store distribution. Record the exact BOM forecast, observation and warning products, their access and authentication requirements, permitted polling and caching, attribution and redistribution terms.
- **Done when:** Access and terms are confirmed for every selected product and the intended distribution path.
- **Blockers:** The intended distribution path and product-specific terms still need confirmation.

## 3. Build the national data pipeline

- **Status:** Blocked by milestone 2.
- **Deliverables:** Ingest approved named-location forecasts, build a searchable national location index, and keep station observations and published warning areas separate. Serve a small JSON API only if the confirmed terms permit it.
- **Done when:** The index covers the named locations in the approved products across all states and territories, and tests cover stale observations, missing forecasts and unavailable warnings.
- **Blockers:** Confirmed BOM access and reuse terms for live ingestion and any planned data serving.

## 4. Connect the Apple TV app

- **Status:** Not started.
- **Deliverables:** Connect the app to live data, show the reporting station and observation time, label stale data, and distinguish ‘warnings unavailable’ from ‘no active warnings’.
- **Done when:** The app works end to end on Apple TV for representative locations across Australia and handles network and feed outages without presenting stale data as current.
- **Blockers:** Milestones 1 and 3.

## 5. Run a release pilot

- **Status:** Not started.
- **Deliverables:** Run the dashboard on a real Apple TV and check data refresh, Siri Remote focus, ambient transitions and warning visibility.
- **Done when:** The pilot passes and the build is ready for the distribution path confirmed in milestone 2.
- **Blockers:** Milestone 4.
