# NYC Mobility, Air Quality & Economy — a Microsoft Fabric Data Platform

An end-to-end analytics platform built on Microsoft Fabric that integrates three
unrelated open data domains — urban mobility, air quality and macroeconomics — into a
single lakehouse and a dimensional warehouse, following a medallion
(Bronze → Silver → Gold) architecture.

**Analytical question:** does yellow-taxi activity leave a measurable signature in New
York's air?

**Answer: no — and the weekly profile shows why.** Taxi demand and combustion-related
NO₂ follow *different* weekly rhythms in New York. NO₂ peaks on Monday and declines
steadily through the week; taxi trips do the opposite, bottoming out on Sunday and
Monday and peaking Thursday to Saturday. Two signals driven by different human
behaviours — commuting versus leisure travel — cannot correlate, and they don't.

---

## Contents

- [Architecture](#architecture)
- [Data sources](#data-sources)
- [Fabric components used](#fabric-components-used)
- [Repository structure](#repository-structure)
- [Results](#results)
- [Data dictionary (Gold)](#data-dictionary-gold)
- [Data quality report](#data-quality-report)
- [Design decisions](#design-decisions)
- [Limitations](#limitations)
- [Environment constraints](#environment-constraints)
- [Governance](#governance)
- [Reproducing this project](#reproducing-this-project)

---

## Architecture

```
  SOURCES                INGESTION              BRONZE          SILVER            GOLD
  ───────                ─────────              ──────          ──────            ────

  NYC TLC            ┌─ Data Pipeline ──┐
  yellow taxi   ───► │  ForEach + Copy  │ ──►  Files/taxi/  ─►  silver_taxi   ─┐
  (Parquet)          │  (binary)        │      3 × Parquet      11.2M → 8.55M  │
                     └──────────────────┘                                      │
                                                                               │
  OpenAQ v3          ┌─ Notebook ───────┐      bronze_air_*  ─►  silver_air_*  ─┤
  air quality   ───► │  paginated REST  │ ──►  + raw JSON        hourly/daily   │
  (JSON API)         │  X-API-Key       │                                       │
                     └──────────────────┘                                       ├─►  WH_Gold
                                                                               │    star schema
  World Bank         ┌─ Dataflow Gen2 ──┐      bronze_gdp_raw ─► silver_gdp   ─┤    5 dims
  GDP (JSON)    ───► │  Power Query     │ ──►                                   │    2 facts
                     └──────────────────┘                                       │    1 view
                                                                               │
  ECB daily FX       ┌─ Dataflow Gen2 ──┐      bronze_fx_raw  ─► silver_fx    ─┘
  USD/EUR (CSV) ───► │  Web.Contents    │ ──►                    forward-filled
                     └──────────────────┘
```

Three sources, three deliberately different ingestion mechanisms — files, a paginated
authenticated API, and simple HTTP endpoints — each matched to the Fabric tool that
fits it.

---

## Data sources

| Source | Format | Ingestion | Volume | Grain |
|---|---|---|---|---|
| [NYC TLC yellow taxi](https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page) | Parquet, monthly | Data Pipeline (binary copy) | 3 files × ~56 MB, 11 198 026 rows | one trip |
| [OpenAQ v3](https://docs.openaq.org/) | JSON REST, paginated | PySpark notebook | 12 stations / 13 sensors | hourly measurement |
| [World Bank](https://api.worldbank.org/v2/country/USA/indicator/NY.GDP.MKTP.CD) | JSON | Dataflow Gen2 | 66 rows (1960–2025) | year |
| [ECB Data Portal](https://data-api.ecb.europa.eu/service/data/EXR/D.USD.EUR.SP00.A) | CSV | Dataflow Gen2 | ~2 800 rows | business day |

**Analysis period:** 2025-01-01 → 2025-03-31 (Q1 2025), 90 days.

---

## Fabric components used

| Component | Where |
|---|---|
| **Lakehouse** | `LH_Bronze` (raw landing), `LH_Silver` (cleaned Delta tables) |
| **Warehouse** | `WH_Gold` (star schema, T-SQL, cross-database reads from Lakehouse) |
| **Data Pipeline** | `PL_Bronze_Taxi` — `ForEach` over a month array + parameterised `Copy data` |
| **Dataflow Gen2** | `DF_Bronze_FX`, `DF_Bronze_GDP` — Power Query / M |
| **Notebooks (PySpark)** | ingestion, cleaning, dimension generation, analysis |
| **SQL analytics endpoint** | Warehouse reads Silver Delta tables directly — no data copy |

---

## Repository structure

```
.
├── README.md
├── notebooks/            # exported .ipynb — probes, ingestion, Silver, analysis
├── sql/                  # CTAS scripts for the Gold star schema and the view
└── docs/charts/          # exported figures
```

> Notebooks render directly on GitHub including cell outputs — the quickest way to
> review the work without running anything.

---

## Results

Daily city-level series, Q1 2025. `n = 90` days; `n = 86` where Fort Lee is involved
(four days failed the coverage threshold).

### Descriptive

| Metric | Mean | Std | Min | Max |
|---|---|---|---|---|
| Taxi trips / day | 95 006 | 11 749 | 65 733 | 117 758 |
| Revenue / day, USD | 2 648 210 | 302 288 | 1 955 703 | 3 361 046 |
| PM2.5, NYC background (µg/m³) | 7.24 | 3.03 | 2.94 | 15.13 |
| PM2.5, Fort Lee near-road (µg/m³) | 6.16 | 3.43 | 1.52 | 14.93 |
| NO₂, Fort Lee near-road (ppm) | 0.0184 | 0.0074 | 0.0062 | 0.0384 |

NO₂ values fall squarely in the expected urban range (0.01–0.04 ppm), confirming the
reported unit.

### Correlations

| Relationship | n | Pearson r | p | Spearman ρ |
|---|---|---|---|---|
| Trips ↔ NO₂ (Fort Lee) | 86 | +0.138 | 0.206 | +0.096 |
| Trips ↔ PM2.5 (**same station**) | 86 | +0.054 | 0.619 | +0.056 |
| Trips ↔ PM2.5 (NYC background, 10 stations) | 90 | −0.102 | 0.341 | −0.146 |
| Trips ↔ PM2.5 near-road − background | 86 | **+0.313** | **0.0034** | +0.312 |

Restricted to weekdays (excluding US federal holidays), every relationship weakens
further and the NO₂ coefficient changes sign:

| Relationship | n | Pearson r | p |
|---|---|---|---|
| Weekdays: trips ↔ NO₂ | 59 | −0.121 | 0.362 |
| Weekdays: trips ↔ PM2.5 (Fort Lee) | 59 | −0.096 | 0.469 |
| Weekdays: trips ↔ PM2.5 (background) | 61 | −0.203 | 0.118 |

**No robust relationship between yellow-taxi volume and pollutant levels was found.**
Only one coefficient reaches significance, and it is discussed with caveats below.

### Why — the weekly profile

![Weekly profile](docs/charts/03b_weekly_profile.png)

| Day | Trips | NO₂ (ppm) | PM2.5 near-road | PM2.5 background |
|---|---|---|---|---|
| Monday | 81 153 | **0.0223** | 7.32 | 8.42 |
| Tuesday | 95 742 | 0.0209 | 6.04 | 7.06 |
| Wednesday | 99 305 | 0.0187 | 5.65 | 6.43 |
| Thursday | **105 576** | 0.0188 | 5.59 | 6.63 |
| Friday | 100 691 | 0.0185 | 6.53 | 7.58 |
| Saturday | 101 930 | 0.0153 | 6.01 | 7.05 |
| Sunday | 80 699 | **0.0138** | 6.07 | 7.52 |

This table is the most informative output of the analysis. NO₂ declines almost
monotonically from Monday to Sunday — the classic signature of commuter and freight
traffic. Taxi demand peaks on Thursday and stays high through Saturday, collapsing on
Sunday and Monday — the signature of leisure and nightlife travel.

The two series are governed by **different weekly rhythms**, which is sufficient on its
own to drive their correlation toward zero. A null result here is not a failure of
measurement; it reflects a real structural difference in what the two quantities
describe.

### The one significant coefficient

The difference between Fort Lee PM2.5 and the NYC background mean correlates with taxi
volume at r = +0.313 (p = 0.0034). This figure should be treated cautiously:

The mean of that difference is **−1.18 µg/m³** — the "near-road" station is on average
*cleaner* than the NYC background. Fort Lee sits in suburban New Jersey, while the ten
background monitors are in dense urban Manhattan, the Bronx and Brooklyn. The quantity
therefore measures a **cross-river air-quality gradient**, not a near-road increment,
and that gradient responds strongly to wind direction — an uncontrolled variable.
The correlation is suggestive, not evidence of a traffic effect.

### Other figures

| | |
|---|---|
| ![Daily mobility](docs/charts/01_mobility_daily.png) | ![Top pickup zones](docs/charts/01b_top_pickup_zones.png) |
| ![Air quality](docs/charts/02_air_quality_daily.png) | ![Mobility vs pollution](docs/charts/03_mobility_vs_pollution.png) |

![Revenue USD vs EUR](docs/charts/04_revenue_usd_eur.png)

---

## Data dictionary (Gold)

### `DimDate` — 90 rows, grain: calendar day

| Column | Type | Description |
|---|---|---|
| `date_key` | date | calendar date (PK) |
| `year`, `quarter`, `month`, `day` | int | calendar parts |
| `day_of_week` | int | 1 = Sunday |
| `day_name` | varchar | weekday name |
| `is_weekend` | bit | Saturday or Sunday |
| `is_us_holiday` | bit | US federal holiday — 3 in Q1 2025 |

### `DimZone` — 265 rows, grain: TLC taxi zone

| Column | Type | Description |
|---|---|---|
| `zone_key` | int | TLC `LocationID` (PK) |
| `borough` | varchar | NYC borough |
| `zone_name` | varchar | zone name |
| `service_zone` | varchar | TLC service class |

> `zone_key` 264 and 265 are TLC's own *Unknown* / *Outside of NYC* placeholders. Trips
> carrying them are retained — they are real trips with an undetermined pickup zone —
> and excluded at query time in zone-level analysis.

### `DimStation` — 12 rows, grain: monitoring station

| Column | Type | Description |
|---|---|---|
| `station_key` | int | OpenAQ location id (PK) |
| `station_name` | varchar | station name |
| `lat`, `lon` | float | coordinates |
| `state` | varchar | `NY` or `NJ` |
| `is_near_road` | bit | deliberately sited adjacent to a highway |
| `is_background` | bit | NYC urban background station |
| `has_pm25`, `has_no2` | bit | parameters reported |

### `DimFX` — grain: calendar day

| Column | Type | Description |
|---|---|---|
| `date_key` | date | calendar date (PK) |
| `rate_usd_per_eur` | float | ECB reference rate, **USD per 1 EUR** |
| `is_filled` | bit | carried forward from the previous trading day |

### `FactTaxiDaily` — grain: (date, pickup zone)

| Column | Type | Description |
|---|---|---|
| `date_key`, `zone_key` | date, int | FK to `DimDate`, `DimZone` |
| `trip_count` | bigint | trips originating in the zone |
| `passenger_total` | bigint | summed passenger count |
| `distance_total_mi` | float | summed trip distance |
| `fare_total_usd` | float | summed total amount |
| `fare_total_eur` | float | `fare_total_usd / rate_usd_per_eur` |
| `fare_avg_usd` | float | mean fare |
| `duration_avg_min` | float | mean trip duration |
| `cbd_fee_total_usd` | float | Manhattan CBD congestion fee collected |

### `FactAirQualityDaily` — grain: (date, station)

| Column | Type | Description |
|---|---|---|
| `date_key`, `station_key` | date, int | FK to `DimDate`, `DimStation` |
| `pm25_avg`, `pm25_max` | float | µg/m³ |
| `no2_avg`, `no2_max` | float | ppm |
| `pm25_hours`, `no2_hours` | int | hourly observations behind the daily value |
| `pm25_coverage`, `no2_coverage` | float | observed hours ÷ 24 |

### `vw_DailyCity` — 90 rows

Joins both facts through `DimDate` and exposes trips, revenue, city-background PM2.5,
near-road PM2.5 and NO₂ as one row per day. This view is what the analysis notebook
consumes.

**The two fact tables do not join to each other.** `FactTaxiDaily` is dimensioned by
zone, `FactAirQualityDaily` by station, and their only shared dimension is `DimDate`.
This is a property of the data, not a modelling shortcut: TLC publishes zone polygons
while OpenAQ publishes point coordinates, and relating them requires a spatial join
against the TLC shapefile, deliberately kept out of scope.

---

## Data quality report

### Taxi — rejection rules

Rows were **flagged** before being filtered, so each rule's cost could be measured
independently. Counts do not sum to the number of rows removed, because a single row
frequently violates several rules at once — a zero-distance trip usually also has zero
duration.

| Rule | Threshold | Rationale |
|---|---|---|
| `bad_period` | pickup outside Q1 2025 | monthly files leak across boundaries; the January file contains trips starting 2024-12-31 |
| `bad_distance` | ≤ 0 or > 200 mi | observed maximum was **276 423 miles**, eleven times around the Earth |
| `bad_fare` | negative amounts | observed minimum total was **−901 USD** (refunds and disputes) |
| `bad_pax` | 0 or NULL passengers | |
| `bad_duration` | ≤ 0 or > 12 h | |

| Month | Input | `bad_period` | `bad_distance` | `bad_fare` | `bad_pax` | `bad_duration` | Retained | Retention |
|---|---|---|---|---|---|---|---|---|
| 2025-01 | 3 475 226 | 21 | 91 015 | 144 439 | 564 805 | 3 091 | 2 815 124 | 81.0 % |
| 2025-02 | 3 577 543 | 0 | 99 922 | 183 043 | 828 688 | 6 149 | 2 656 434 | 74.3 % |
| 2025-03 | 4 145 257 | 4 | 103 901 | 209 132 | 939 378 | 23 494 | 3 078 956 | 74.3 % |
| **Total** | **11 198 026** | **25** | **294 838** | **536 614** | **2 332 871** | **32 734** | **8 550 514** | **76.4 %** |

**The `bad_pax` rule is the dominant cost and, in hindsight, too strict.** It removed
2.33 million rows — 21 % of the raw data — because `passenger_count` was zero or NULL.
A missing passenger count does not make a trip invalid: the field is simply not reported
by some vendors, and none of the analysis depends on it. A revised pipeline would retain
these rows and treat `passenger_count` as nullable.

The practical impact on the findings is expected to be limited: if the missing-value rate
is roughly constant across days, daily trip counts are scaled down near-uniformly and
correlations are largely unaffected. This has not been verified, and it is recorded here
as a known defect rather than silently corrected.

Schemas were verified identical across all three monthly files (20 columns, no drift).

### Air quality — station selection

A bounding box over the New York metro area returned **75 OpenAQ locations**. Only **27**
are government reference monitors (`provider = AirNow`, `isMonitor = true`); the other 48
are low-cost consumer sensors (AirGradient, Clarity) which drift, are humidity-sensitive
and have fragmented histories. Only reference monitors were used.

Stations excluded:

| Station | Reason |
|---|---|
| `642` PS 19 | no data after 2017-12 |
| `662` Division Street | no data after 2020-02 |
| `8749` Queens Near-road | metadata reports an active range of 2018 → 2026, but the series holds only **1 825 of ~3 160 days** and **zero days inside Q1 2025** |

The `8749` case cost the project its only near-road site inside New York City, and is the
clearest illustration of why density must be verified independently: `datetimeFirst` /
`datetimeLast` describe the *extent* of a series, not its completeness.

### Air quality — daily completeness

Daily values were computed from hourly observations; a day was retained only when
**≥ 75 % of hours (18 of 24)** were present. Without this filter a day represented by a
single 04:00 reading would carry the same weight as a day with full coverage — a case
observed directly in the source (`percentComplete: 4.0`, all quantiles identical,
standard deviation `null`).

**25 of 997 station-days were dropped (2.5 %).** Retained coverage per station, out of 90:

| Station | Days | | Station | Days |
|---|---|---|---|---|
| 384 CCNY | 90 | | 665 Bronx-IS74 | 90 |
| 625 Manhattan/IS143 | 89 | | 857 Fort Lee Near Road | 86 |
| 626 Bronx-IS52 | 90 | | 292229 Morrisania | 87 |
| 628 Maspeth | 87 | | 496096 Port Richmond | 88 |
| 631 Queens | 90 | | 648 Bklyn-PS 314 | 90 |
| 664 Bklyn-PS274 | 85 | | | |

Units were verified before aggregation: PM2.5 is reported in µg/m³ (23 404 hourly
records), NO₂ in ppm (2 027 records). Mixing them in one average would have been silent
and fatal.

### API behaviour worth recording

OpenAQ v3 aggregate endpoints accept **different query parameter names** than the raw
measurements endpoint: `/hours` uses `datetime_from` / `datetime_to`, while `/days`
requires `date_from` / `date_to`. Unknown parameters are **silently ignored** rather than
rejected, so a filtered request appears to succeed while returning the sensor's entire
history. This was detected only by comparing the returned row count against the expected
number of days.

---

## Design decisions

**Near-road versus background.** Stations deliberately sited next to highways capture the
traffic contribution to air quality; urban background stations do not. The `is_near_road`
flag carries that distinction through the model.

**NO₂ sourced from New Jersey.** No monitoring station inside the five boroughs reports
NO₂ — all six NO₂ stations in the metro area are in New Jersey. Fort Lee Near Road sits at
the George Washington Bridge approach, a principal vehicle entrance to Manhattan. The metro
airshed does not respect the state line, but the station is not inside the taxi zones, so
NO₂ is treated as a **regional traffic indicator**, not a local measurement. The results
section shows this distinction matters.

**Local time throughout.** TLC timestamps are `timestamp_ntz` — New York local time without
a zone. OpenAQ returns both `utc` and `local`; the local value was used, parsed by character
position rather than timestamp casting so Spark could not normalise it to the session
timezone. Both domains therefore share one time reference and the daily join aligns exactly.
Using UTC would have shifted the day boundary by five hours and quietly skewed every daily
aggregate.

**Currency conversion direction.** The ECB series `D.USD.EUR.SP00.A` expresses **USD per 1
EUR**, so USD is converted to EUR by **division**. The inverse yields plausible-looking
figures wrong by roughly a factor of two; a validation query asserts that
`fare_total_usd / fare_total_eur` lies in the 1.05–1.10 range.

**Silver cleans, Gold aggregates.** Silver keeps trip-level grain; aggregation to
(date, zone) happens in Gold. Air quality is the exception — hourly observations are rolled
up to days in Silver, because the day is the natural grain of the fact and the coverage
ratio must be computed before the threshold can be applied.

**Both Pearson and Spearman reported.** Pearson detects linear association and is sensitive
to outliers; Spearman works on ranks and is robust. Here they agree closely, which indicates
the near-zero coefficients are not an artefact of outliers.

---

## Limitations

- **Weather is not controlled for.** Wind, temperature and precipitation dominate
  day-to-day pollutant variance and are the most important missing covariate. Any traffic
  signal is likely buried beneath them.
- **Yellow taxis are a small share of total traffic** — roughly 95 000 trips per day in a
  metro area with millions of vehicle movements, and concentrated in Manhattan rather than
  near the monitoring station.
- **The NO₂ station lies outside the taxi zones**, roughly 10 km from the NYC background
  monitors and across the Hudson. It measures bridge and commuter traffic, not Manhattan
  taxi activity.
- **One quarter of data.** A single winter-to-spring quarter cannot separate seasonal
  effects from secular trends, and `n = 86–90` gives limited statistical power (|r| > 0.21
  is required for significance at α = 0.05).
- **The `bad_pax` filter removed 21 % of trips** — see the quality report.
- **Manhattan congestion pricing** took effect inside the analysis window, visible in the
  `cbd_congestion_fee` column. Its effect was not isolated.
- **Correlation is not causation.** No causal claim is made in either direction.

---

## Environment constraints

Documented because they shaped the implementation:

| Constraint | Consequence |
|---|---|
| Fabric trial unavailable in the university tenant and in a personal tenant | Ran on a paid **F2** capacity funded by an Azure for Students credit |
| Regional capacity quota of 4 CU | Scaling to F8 was rejected; the heaviest Spark step was restructured to run month-by-month, with column pruning applied before the shuffle |
| F2 permits a single concurrent Spark session | Notebooks were run strictly sequentially |
| Git integration disabled at tenant level by the administrator | Version control is maintained by manual export of notebooks and SQL into this repository |

---

## Governance

**Licensing.** NYC TLC trip records and World Bank indicators are open data. ECB reference
rates are published for free reuse. OpenAQ returns per-station licence metadata; the AirNow
stations used here are marked `US Public Domain`.

**Secrets.** The OpenAQ API key is not stored in this repository. Notebooks contain a
placeholder; the real key is held outside version control and supplied at runtime.
Credential files (`.env`, `secrets.json`, `*.key`) are excluded via `.gitignore`.

**Lineage.** Fabric generates workspace-level lineage automatically across pipelines,
dataflows, notebooks, lakehouses and the warehouse.

**Refresh.** Pipelines and dataflows are scheduled daily. The warehouse layer is rebuilt by
the CTAS scripts in `sql/`.

---

## Reproducing this project

1. Create a Fabric workspace backed by a capacity (F2 is sufficient) and add `LH_Bronze`,
   `LH_Silver` (Lakehouses) and `WH_Gold` (Warehouse).
2. Register for a free [OpenAQ API key](https://openaq.org/) and supply it to the notebooks
   at runtime, keeping it out of version control.
3. Import the notebooks from `notebooks/`, setting `LH_Bronze` or `LH_Silver` as the default
   lakehouse as indicated in each.
4. Recreate `PL_Bronze_Taxi` (ForEach over `['2025-01','2025-02','2025-03']`, binary Copy
   from the TLC CloudFront endpoint into `Files/taxi/`) and the two Dataflows.
5. Run the notebooks in order: Bronze → Silver → dimension generation.
6. Execute the scripts in `sql/` against `WH_Gold`.
7. Run the analysis notebook.

---

**Author:** Rinat Yerkinbek · Itransition Data Engineer internship, autumn 2026
