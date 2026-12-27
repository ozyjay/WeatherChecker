# BOM access review

Reviewed 27 December 2026. The current pilot is for personal use on one Apple TV. The Queensland pilot uses the same two products as the original Cairns pilot.

## Access and reuse

These conditions apply to each product below unless BOM specifies different terms.

- The [weather catalogue](https://www.bom.gov.au/catalogue/data-feeds.shtml) and [anonymous FTP guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_Anonymous_FTP_Service_user_guide.pdf) document automated access under `ftp://ftp.bom.gov.au/anon/gen/fwo/` with anonymous FTP login and no API key. Availability is not guaranteed. Check each product's availability and file type against the [public product list](https://www.bom.gov.au/catalogue/anon-ftp.shtml) before integration.
- Under [BOM's default terms](https://www.bom.gov.au/copyright/), personal or internal downloading, use and copying are allowed. Supplying material to others and commercial use require separate permission. No public API, public cache or redistribution via an app is approved. A free app would still need its proposed data delivery assessed.
- The FTP guide asks clients to consider publication frequency. A numeric polling allowance, cache duration, permission to serve a private device via a backend, required credit wording and any product-specific exceptions remain unverified for all three families. FTP delete times describe server retention. Do not assume a Creative Commons licence or display the BOM logo.
- For publication, seek [Registered User Services](https://reg.bom.gov.au/) terms covering the selected products, attribution, derived JSON, caching, redistribution and commercial status. The guides describe registered FTP and cloud SFTP. Account credentials, subscription scope, approved rates and costs remain unconfirmed. Keep credentials off the TV and out of Git.

## Queensland personal-use pilot

The existing personal-use scope, FTP access, attribution, polling and reuse limits below cover both statewide files. The app decodes all Queensland point locations in one pass. Switching towns reuses the same downloads. The device saves the selected location ID and name, the update preference and request times. Weather values and the full catalogue stay in memory. A fresh launch with updates enabled requests both feeds for Queensland once the ten-minute minimum for each has elapsed.

| Data | Documented product | Pilot behaviour |
| --- | --- | --- |
| Town forecast | Queensland Précis XML, `ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ11295.xml`. [Text forecasts guide](https://www.bom.gov.au/catalogue/Bureau_of_Meteorology_text_forecasts_user_guide.pdf) | Index Queensland location AACs and match the period to the local date. Mark forecasts stale after eight hours, based on the longest routine issue gap plus a buffer. |
| Station observation | Queensland ten-minute station XML, `ftp://ftp.bom.gov.au/anon/gen/fwo/IDQ60920.xml`. [Observations guide](https://www.bom.gov.au/catalogue/Observations-XML.pdf) | Match station metadata independently for each town. Cairns Aero uses BOM 031011 and WMO 94287. Show the station and observation time. Mark readings stale at 30 minutes. |
| Warnings | Queensland coverage and freshness are unverified. | Both modes show “Warnings unavailable”. |

The forecast index uses the location AAC, with aliases for the existing Brisbane, Cairns and Richmond selections. The station feed has its own BOM and WMO identifiers. For Cairns the app requires both identifiers above. Elsewhere it looks for a unique station description matching the town in the same forecast district. If there is no exact match it accepts one unambiguous match with an Airport, Aero, Aerodrome, AWS, Airport AWS or Township suffix. This is a pilot matching rule. BOM has not certified each pairing. The dashboard displays the station name from the observation product and leaves readings unavailable for unmatched or ambiguous locations.

Personal downloading and use rely on BOM's published default terms for anonymous FTP. The app uses anonymous access with no API key and attributes live data to **Bureau of Meteorology** in both views. Product-specific credit wording beyond the default terms remains unverified. The app keeps only decoded display values in memory for the session, with the URL cache disabled. There is no server, disk data cache or redistribution. BOM documents the [anonymous FTP service for automated downloads](https://www.bom.gov.au/catalogue/data-feeds.shtml) and advises aligning downloads with each product's update frequency. It does not publish a numeric allowance for requests or confirm a service guarantee.

The TV requests both files when the user starts updates. After a successful download, it waits for the next routine issue with a short publication buffer. Queensland forecasts are checked at 03:15, 09:05, 15:15 and 21:05 AEST. Station observations are checked two minutes after each ten-minute issue. The app spaces attempts for each product at least ten minutes apart, including after pause or wake. On resumption it checks only the latest due issue. If tvOS reports no network path, the app defers due requests until connectivity returns.

Failed or interrupted downloads can retry the same issue after 10, 20, then 40 minutes and hourly thereafter. A new issue takes priority over this delay, subject to the ten-minute minimum. This keeps observations on their usual cadence. Each product returns to its routine schedule on success. These are app settings for the personal pilot. BOM has not confirmed numeric polling or retry limits.

The station HTTPS JSON path returned HTTP 403 during verification. Both public FTP XML products were reachable. FTP is unencrypted and Foundation's built-in loader is deprecated. This pilot relies on it while a supported secure BOM delivery path remains unconfirmed. [Apple networking guidance](https://developer.apple.com/documentation/technotes/tn3151-choosing-the-right-networking-api)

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

Resolve how to establish complete current coverage, including cancellations, omitted files, partial updates, precinct boundaries and feed health. The [RSS guide](https://www.bom.gov.au/rss/rss-guide.shtml) describes titles, links and update times. The [RSS terms](https://www.bom.gov.au/rss/?f=f1) require a functional link to the full Bureau article. The state summaries do not establish complete current coverage for Cairns. CAP cancellation also varies by hazard, including alert-level cancellation for severe weather and information-block cancellation for cyclones and floods. Confirm spatial coverage, all required products and health or completeness signals with BOM before treating a missing warning as an all-clear. Keep warnings synthetic until an authoritative coverage and freshness check is available.
