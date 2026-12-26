# BOM access review

Reviewed 26 December 2026. The prototype uses synthetic data only. The current pilot is for personal use on one Apple TV. No product is cleared for live use in this build.

## Access and reuse

These conditions apply to each product below unless BOM specifies different terms.

- The [weather catalogue](https://www.bom.gov.au/catalogue/data-feeds.shtml) and [anonymous FTP guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_Anonymous_FTP_Service_user_guide.pdf) document automated access under `ftp://ftp.bom.gov.au/anon/gen/fwo/` with anonymous FTP login and no API key. Availability is not guaranteed. Check each product's availability and file type against the [public product list](https://www.bom.gov.au/catalogue/anon-ftp.shtml) before integration.
- Under [BOM's default terms](https://www.bom.gov.au/copyright/), personal or internal downloading, use and copying are allowed. Supplying material to others and commercial use require separate permission. No public API, public cache or redistribution via an app is approved. A free app would still need its proposed data delivery assessed.
- The FTP guide asks clients to consider publication frequency. A numeric polling allowance, cache duration, permission to serve a private device via a backend, required credit wording and any product-specific exceptions remain unverified for all three families. FTP delete times describe server retention. Do not assume a Creative Commons licence or display the BOM logo.
- For publication, seek [Registered User Services](https://reg.bom.gov.au/) terms covering the selected products, attribution, derived JSON, caching, redistribution and commercial status. The guides describe registered FTP and cloud SFTP. Account credentials, subscription scope, approved rates and costs remain unconfirmed. Keep credentials off the TV and out of Git.

## Cairns personal-use pilot

| Data | Documented candidate | Pilot behaviour |
| --- | --- | --- |
| Town forecast | Queensland Précis XML, `IDQ11295.xml` via anonymous FTP. [Text forecasts guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_text_forecasts_user_guide.pdf) | Select Cairns by location type and exact name, then select the period for its local date. Confirm its published area code before enabling ingestion. |
| Station observation | Cairns Aero, BOM station 031011, WMO 94287. The station page lists `/fwo/IDQ60801/IDQ60801.94287.json` under Other formats. [Observation product page](https://www.bom.gov.au/products/IDQ60801/IDQ60801.94287.shtml) · [72-hour observation guide](https://www.bom.gov.au/catalogue/72_hr_historical_obs.pdf) | Select the latest valid Cairns Aero temperature by UTC timestamp. The dashboard shows the station name and observation time. |
| Warnings | Cairns coverage and freshness are unverified. | Both modes show “Warnings unavailable”. |

The pilot uses synthetic fixtures and has no backend. Before enabling direct automated downloads, confirm the approved transport and polling cadence for each product, local retention and credit requirements. The station guide's half-hourly product description does not establish a permitted HTTP polling rate. The parsers have only been tested against fixtures.

## Forecasts and observations

The [text forecasts guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_text_forecasts_user_guide.pdf) (tables 2–3) identifies Précis XML packages with daily extremes, short forecasts and chance of rain. Use the published point-place IDs (AAC, see IDM00013), including NSW and ACT in one package. The [state observations guide](https://www.bom.gov.au/catalogue/Observations-XML.pdf) lists station XML products issued every ten minutes on the hour and at ten-minute intervals. File candidates use the product ID followed by `.xml`.

| Coverage | Précis ID | Routine local issue times | Observations ID |
| --- | --- | --- | --- |
| NSW and ACT | IDN11060 | 04:15, 10:00, 16:00, 22:00 | IDN60920 |
| NT | IDD10207 | 02:40, 08:30, 14:40, 20:30 | IDD60920 |
| QLD | IDQ11295 | 03:10, 09:00, 15:10, 21:00 | IDQ60920 |
| SA | IDS10044 | 03:45, 09:30, 15:30, 21:30 | IDS60920 |
| TAS | IDT16710 | 04:10, 10:00, 16:10, 22:00 | IDT60920 |
| VIC | IDV10753 | 04:00, 10:00, 16:05, 22:00 | IDV60920 |
| WA | IDW14199 | 01:00, 07:00, 13:00, 19:00 | IDW60920 |

Reconcile IDs and counts separately per jurisdiction against approved location lists. Check for additional named places in city, town and island products, verify AAC stability and map local time zones before claiming national coverage. Confirm station suitability independently and retain station identifiers, measurement times and units. Derive stale cut-offs from actual product validity and issue timing before connecting the app.

## Warnings

The [warning products guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_warning_products_user_guide.pdf) (sections 6–11 and 14) describes registered bundle IDBZ0011 for Australia. It excludes IDB00017 (specific hazard boundaries) and IDBZ0027 (cyclone event data). Most individual warnings are also available anonymously. Verify the required individual IDs, geographic precision, formats and entitlements by hazard. A bundle code is a subscription identifier.

For example, coastal hazard warnings include IDQ21137 in Queensland and IDN21137 in NSW. They are event-driven, generally updated six-hourly while active, with cancellations in the same files. District AACs can be coarser than hazard boundaries. Fire weather warnings such as IDN22200 for the ACT have different validity and cancellation rules. Do not apply one expiry rule across products.

Resolve how to establish complete current coverage, including cancellations, omitted files, partial updates, precinct boundaries and feed health. The [RSS guide](https://www.bom.gov.au/rss/rss-guide.shtml) describes titles, links and update times. These alone cannot verify a town-level all-clear. Keep warnings synthetic until an authoritative coverage and freshness check is available.
