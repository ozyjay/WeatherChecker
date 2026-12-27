# MVP delivery plan

The MVP covers BOM-published named forecast locations nationwide. Radar, maps and forecasts for arbitrary points are out of scope. Use only documented Bureau of Meteorology (BOM) weather products.

Start milestones 1 and 2 in parallel. Synthetic fixtures cover UI and parser development; milestone 2 gates live ingestion and distribution, not prototyping.

## 1. Test the TV experience

- **Status:** Synthetic prototype implemented. Simulator checks are recorded in the [test and pilot log](testing.md). Real-device acceptance is pending.
- **Deliverables:** SwiftUI glance and ambient views with clearly labelled synthetic data, plus a searchable town picker that remembers the last selection. Include fixtures for duplicate town names, missing observations and unavailable warnings.
- **Done when:** On a real Apple TV, you can distinguish towns by state or territory, select one with the Siri Remote, and see it restored on relaunch. Check readability from the couch, focus after returning from ambient mode, and warning visibility in both modes. Check how the app behaves when tvOS starts the screen saver or sleeps; ambient mode is an in-app view, not a promise to keep the TV awake.
- **Blockers:** Real Apple TV and Siri Remote needed for acceptance; no live BOM access needed.

## 2. Confirm BOM access and reuse

- **Status:** [Candidate products and published terms reviewed](bom-access.md). Personal use on one Apple TV is the current scope. Coverage and permitted delivery remain open.
- **Deliverables:** Choose personal use or App Store distribution. For each forecast, observation and warning product, record the product ID, documented access method and authentication, geographic coverage, publication cadence, permitted polling and caching, required attribution, and terms for serving data to the app. Link to the evidence and record unresolved questions.
- **Done when:** The selected products support national named-location forecasts and the intended observation and warning features, and the access and terms cover the proposed architecture and distribution path. If a required product or delivery method cannot be confirmed, keep that part synthetic and revisit the approach or scope; do not launch on an undocumented feed.
- **Blockers:** Product coverage and terms for direct personal use still need confirmation.

## 3. Build the national data pipeline

- **Status:** Local fixture decoding, indexing, station and warning matching, expiry and failure handling implemented. Queensland now indexes named locations from the live Précis file and matches stations from the statewide observation file. National ingestion and coverage checks await milestone 2.
- **Deliverables:** Ingest approved products and index named forecast locations by stable IDs. Map observations to suitable stations and warnings to published areas independently. Define freshness and expiry rules per product from its cadence and validity fields; retain source identifiers and timestamps. Use a small JSON API only if the confirmed terms permit backend caching and serving.
- **Done when:** Compare index counts and IDs with the approved forecast products by state and territory to detect omissions. Fixture tests cover duplicate names, missing or stale data, malformed or partial feeds, warning-area matching and warning expiry. A failed or incomplete warning update must not become an all-clear.
- **Blockers:** Milestone 2 for live ingestion or serving.

## 4. Connect the Apple TV app

- **Status:** Queensland supports opt-in foreground updates of BOM forecasts and observations on independent schedules. The selected location and update preference persist across launches. The [overnight recovery check](testing.md#physical-apple-tv-pilot) needs repeating on hardware. Live warnings, national integration and Apple TV hardware checks remain pending.
- **Deliverables:** Connect the app to the approved data path. Show required BOM attribution, the reporting station and observation time, and the forecast for the selected town’s local date. Label stale and missing data. Show ‘no active warnings’ only when a fresh, complete warning update covers the location; otherwise show that warning status cannot be verified.
- **Done when:** Test at least one location per state and territory on Apple TV, including locations in different time zones. Simulate a cold start offline, a feed outage after a successful refresh, and recovery. Verify that old data is not presented as current and unavailable warnings are not presented as an all-clear.
- **Blockers:** Milestones 1 and 3.

## 5. Run a release pilot

- **Status:** [Pilot checklist prepared](testing.md). Real-device pilot pending.
- **Deliverables:** Run a real-device pilot across at least two scheduled refreshes and one sleep/wake cycle. Use controlled fixtures to exercise warning states even if no live warning is active during the pilot.
- **Done when:** Record pass/fail results for scheduled refresh, recovery after wake, Siri Remote focus, ambient transitions and warning visibility in both modes. Resolve failures that affect data accuracy, warning visibility or basic navigation before using the distribution path confirmed in milestone 2.
- **Blockers:** Milestone 4.
