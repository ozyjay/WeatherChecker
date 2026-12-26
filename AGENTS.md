# AGENTS.md

## Project

Build a SwiftUI weather app for Apple TV (tvOS), covering named locations across Australia. It should work both as a quick forecast and as a dashboard people can leave on. Use only official Bureau of Meteorology (BOM) weather data.

Read `README.md` for scope, data decisions and milestones. Use Australian English in documentation and UI.

## Working rules

- Use documented BOM products only. Do not scrape BOM pages, use private app endpoints or fall back to third-party weather data.
- Before enabling live ingestion or distribution, record the exact product, access method, permitted polling and caching, attribution and redistribution terms. Anonymous access does not imply permission to redistribute. Mark unverified details as such.
- Keep town forecasts, station observations and warning areas distinct. Never label a station reading as a town measurement without showing the station name and observation time.
- Distinguish missing or stale data from valid values. In particular, an unavailable warnings feed is not the same as no active warnings.
- Keep the interface readable from the couch and usable with the Siri Remote. Keep active warnings visible in both glance and ambient views.
- Use synthetic, clearly labelled fixtures for development until live access and reuse are confirmed. Cover missing and stale data, warning states and remote focus in tests as those features are added. Do not commit credentials or unapproved copies of BOM data.
- Update the docs when scope or data decisions change. Report which checks were run and which remain unverified.
