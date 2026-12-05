# Microsoft Fabric Warehouse T-SQL Scripts

Welcome to this repository of T-SQL scripts specifically designed for use within Microsoft Fabric's Data Warehouse. These scripts are intended to help you manage, query, and optimize your data warehouse workloads.

## Purpose

This repository aims to provide a collection of useful T-SQL scripts for common tasks.

## Content

The repository is organized into directories based on the category of scripts. For example:

* `Schema/`: Contains scripts for schema management.
* `DataManipulation/`: Contains scripts for data manipulation.
* `QueryOptimization/`: Contains scripts for optimizing queries.
* `Security/`: Contains scripts for security related tasks.
* `Monitoring/`: Contains scripts for monitoring.

Each script file includes comments explaining its purpose and usage.

## Workspace monitoring queries

[WarehouseWorkspaceMonitoring.kql](./Monitoring/WarehouseWorkspaceMonitoring.kql) contains 22
read-only KQL queries for health dashboards, latency and failure regressions, CPU attribution,
SLO tracking, missing activity, and workload anomalies. Run one numbered section at a time
in the workspace monitoring database's KQL editor, not the Warehouse SQL editor.
The file includes setup guidance, optional item filtering, and telemetry limitations.

### Importable Real-Time Dashboard

[WarehouseWorkspaceMonitoring.dashboard.json](./Monitoring/WarehouseWorkspaceMonitoring.dashboard.json)
turns the query pack into a Fabric Real-Time Dashboard with **five pages and 28 query tiles**:

| Page | Contents |
| --- | --- |
| Overview | Contextual execution/success/failure/P95 cards, outcome columns, slowest executions with full operation IDs, and items needing attention with full item IDs. |
| Performance | Slow/expensive executions, latency regressions, duration bands, historical overlap, and CPU concentration. |
| Reliability | SLO tracking, failure regressions, new error codes, cancellations, and unsuccessful-work CPU. |
| Workload | Operation mix, identity fingerprints, hourly patterns, connections, volume anomalies, and CPU trends. |
| Diagnostics | Telemetry quality, generation delay, missing expected activity, and execution details. |

#### Connect and import

1. Enable workspace monitoring in Fabric. Its existing **KQL database must contain
   `WarehouseExecutions`**. This dashboard does not create that database or enable monitoring.
   Querying the monitoring database requires at least the Contributor workspace role.
2. Create a **new, empty Real-Time Dashboard** and switch to Editing mode.
3. Select **Manage > Replace with file**, choose the dashboard JSON as-is, and save.
   No JSON connection edits are needed. Replacing a file replaces the dashboard definition;
   export any customizations before replacing an existing dashboard.
4. Open **Manage > Data sources > Add**, choose **KQL Database**, and select your existing
   workspace-monitoring KQL database from Fabric's catalog. Select **Connect** and give the
   source a recognizable name.
5. In the **Monitoring database** dropdown at the top of the dashboard, choose the source
   you just added. All 28 query tiles use this single selection. Save the dashboard.
   Under **Manage > Parameters**, set this source as the parameter's default for future viewers.
6. Check the Overview page. Use **Time range** and **Item ID** to filter; a blank Item ID
   includes all items in the selected monitoring database.

The initial source named **Setup required - add your monitoring KQL database** is a
nonworking import placeholder, not a real database. Tiles cannot load monitoring data until
you add and select the actual source. The placeholder exists because the dashboard's
data-source parameter requires a default source reference.
After setting your real source as the parameter default, you can remove the setup placeholder.
Do not copy its example IDs or put credentials/tokens in the JSON.

To monitor another workspace, add its monitoring KQL database as another source and select
it in **Monitoring database**. The selector switches sources; it does not combine workspaces.
When switching databases, clear **Item ID**, **Operation ID**, and **Expected item IDs** if they
refer to the previous workspace.

The template enables five-minute automatic refresh, with a one-minute minimum interval.
Review **Manage > Refresh settings** after import; Fabric versions may offer live refresh instead.
Refresh does not remove source telemetry delays or show running queries, and monitoring queries consume capacity.

#### Filters and investigation

- Overview uses readable durations, labels fewer than 30 records/samples as low activity or low
  confidence, and shows **No data** rather than a misleading success/failure percentage when no
  records exist. Scorecards use taller tiles and recommended text sizing to avoid cramped,
  scrolling content. These sample thresholds are guidance, not statistical guarantees.
- Execution outcomes are stacked columns, not interpolated lines; missing buckets are not
  filled with zeros. Colors identify succeeded (teal), failed (red), canceled (amber), and other
  outcomes (gray).
- **Slowest executions** is a table of up to eight executions, sorted by elapsed duration.
  It shows the full `OperationId`, `DurationSeconds`, and outcome instead of rank/time-only
  chart labels. The duration's blue intensity is relative to the returned executions, not a
  health threshold. Right-click a row to investigate in Diagnostics, or copy its operation ID
  into Query Insights as `distributed_statement_id`.
- **Items needing attention** lists up to 20 items with failures, cancellations, unknown statuses,
  P95 above 10 seconds, or fewer than 30 valid duration samples. Its thresholds are examples,
  and an empty table is not proof of health. The first column always contains the full `ItemId`;
  right-click an ID to filter by that item.
- To show friendly item names, edit that tile's query and populate its optional `ItemNames`
  dynamic object with full item GUIDs as keys and display names as values. Without a mapping,
  the separate **Item** column shows item kind. Names never replace or shorten the `ItemId`
  column, and cross-filtering uses the actual ID, not its display name.
- Most tiles use the selected time range, defaulting to the last 24 hours.
- Latency/failure regressions compare one recent hour with the preceding 24 hours, ending five minutes
  before the selected end. New errors use the last hour versus the preceding seven days.
- Volume anomalies use 14 days of history ending at a complete hour before the selected end.
  Historical overlap is limited to six hours within the selected range. These tiles can use different
  lookbacks from the main time picker; their headings explain the difference.
- On Performance, right-click an execution row to drill through to Diagnostics, or paste its
  `OperationId` into the Diagnostics **Operation ID** filter. The selected time range still applies.
  Use the same ID as `distributed_statement_id` in the item's Query Insights SQL view.
- The missing-activity tile checks the 30 minutes before the selected end. Supply comma-separated
  **Expected item IDs**, or a single **Item ID**. With both blank it returns no rows.
- Identity attribution uses SHA-256 fingerprints of complete identity claims, not raw claims.
  These are pseudonymous values, not verified stable user identifiers.

The dashboard uses only completed distributed-query telemetry. CPU hours are not CUs or billing cost;
historical overlap is not live concurrency. Empty regression/anomaly tables do not establish health,
and the template does not create Activator alerts. SLOs and thresholds are examples to tune.
The original KQL pack remains unchanged and is useful for deeper investigation.

Import workflow: [Create a Real-Time Dashboard](https://learn.microsoft.com/en-us/fabric/real-time-intelligence/dashboard-real-time-create).
Source selector: [Data source parameters](https://learn.microsoft.com/en-us/fabric/real-time-intelligence/dashboard-parameters#data-source-parameters).

### Multiple monitoring databases in one Eventhouse

[WarehouseWorkspaceMonitoring.MultiDatabase.dashboard.json](./Monitoring/WarehouseWorkspaceMonitoring.MultiDatabase.dashboard.json)
is a **separate template** with five pages, 58 query tiles and three short design/guide tiles.
It includes metadata-based database discovery, observed-item discovery, four dashboard-scoped base queries, and automatic
database-name metadata lookup.
The original single-database dashboard is unchanged.
Use this variant only when the monitoring KQL databases belong to **one Eventhouse**.
Monitoring databases are read-only: this template requires **no database writes, persistent
functions, setup commands, or separate writable database**.

```text
One Eventhouse
  Monitoring database A / WarehouseExecutions --+
  Monitoring database B / WarehouseExecutions --+--> Dashboard base query --> Tiles
  Monitoring database C / WarehouseExecutions --+                          All / one source

  .show databases --> Monitoring scope: database ID value / friendly name label
                  --> Hidden name map --> Shared enrichment --> Tables / line legends
```

#### Import and connect

1. Create a **new, empty Real-Time Dashboard**, then use **Manage > Replace with file** to
   import the multi-database JSON. Do not replace the original dashboard unless intended.
   Export customizations before replacing any existing dashboard.
2. Add **one existing monitoring KQL database in the shared Eventhouse** through
   **Manage > Data sources > Add > KQL Database**.
   Select it in **Monitoring connection**, save the dashboard, and set it as that parameter's default.
   The template source is labeled **Connect monitoring database** and is deliberately nonworking.
   Display names are labels, not connection-validation messages: binding a database does not
   automatically rename its source. Name the configured source **Warehouse monitoring** or
   another short customer-owned label. Afterward, the setup source can be removed. Do not add every monitoring
   database as a dashboard source; the base query resolves them within the connected Eventhouse.
3. Open **Manage > Base queries > _WarehouseExecutions**. Confirm that its customer-owned
   wildcard `*_Monitoring_item_*_Database` matches exactly the intended monitoring databases.
   This pattern fits the sample names, not every possible Fabric monitoring name.
   If the customer's naming convention differs, change the wildcard and the corresponding
   **Monitoring scope** metadata-query naming filter described below, then save.
   No customer-specific database names are embedded in the template. Customers are responsible
   for compatible `WarehouseExecutions` schemas, access to every referenced database, and
   avoiding duplicate/replicated telemetry sources.
4. Leave **Monitoring scope** on **All**, or select one metadata-listed database. Set **Time range** and,
   optionally, **Item**. **Item ID override** accepts a full item GUID and takes precedence over
   the dropdown. Clear the override, operation, SQL connection, and expected-item filters when
   changing scope or monitoring connection. A different Eventhouse changes which databases
   the wildcard resolves. Scope values now use database IDs instead of source strings:
   reset old saved selections/bookmarks to **All** after upgrading.

The **_WarehouseExecutions** base query still starts its telemetry stream with:

```kusto
union isfuzzy=false withsource=MonitoringSource
    database("*_Monitoring_item_*_Database").WarehouseExecutions
```

It belongs to the **dashboard definition**, not the monitoring database. It performs a
read-only wildcard union, resolves database identity once, and applies optional in-query item
labels. It has **no time, scope or item filter**. It does not copy data, create database objects,
or grant access.
New matching databases are eligible without editing individual tiles or enumerating their names.
Database creation and workspace-monitoring enablement remain customer responsibilities.
Every viewer must have the required query access to the connected and referenced monitoring databases;
the automatic name lookup also requires permission to execute `.show databases`.
Test with a representative viewer account, not only a dashboard editor.
Do not enable `isfuzzy=true` or `best_effort` to hide unavailable sources.

#### Metadata-driven database selection and names

The **Monitoring scope** parameter runs its own unparameterized metadata query:

```kusto
.show databases
| where DatabaseName matches regex @"(?i)^.*_Monitoring_item_.*_Database$"
    or PrettyName matches regex @"(?i)^.*_Monitoring_item_.*_Database$"
| project DatabaseId = tostring(DatabaseName),
    MonitoringDatabaseName = coalesce(PrettyName, DatabaseName)
| order by MonitoringDatabaseName asc, DatabaseId asc
```

Its **value column is DatabaseId**, **label column is MonitoringDatabaseName**, and default is
**All**. Choices do not scan execution records or depend on the selected time range. They can
include idle/empty databases. This is the viewer-visible, naming-filtered metadata inventory:
it does not prove that `WarehouseExecutions` exists, that its schema is compatible, or that
the viewer can read every referenced table.

Keep the regex aligned with the union wildcard. For example, `*_Monitoring_item_*_Database`
corresponds to `(?i)^.*_Monitoring_item_.*_Database$`. Regex metacharacters in a customer's
literal naming convention must be escaped. Both actual names and pretty names are checked.
There are deliberately **two explicit naming locations**, rather than injecting dashboard
parameters into a management request or relying on dynamic database-name compilation.
Keep unrelated databases out of both. The selector resets on connection changes, not time brushing;
clear it explicitly if a database disappears or a saved selection is no longer appropriate.

The hidden **Database names (automatic)** string parameter runs this unparameterized,
read-only management request on the selected **Monitoring connection**:

```kusto
.show databases
| project DatabaseId = tostring(DatabaseName), DatabaseLabel = coalesce(PrettyName, DatabaseName)
| summarize DatabaseNames = make_bag(bag_pack(DatabaseId, DatabaseLabel))
| project DatabaseNames = tostring(DatabaseNames), Label = "Automatic database names"
```

Its single JSON result is the parameter's query-result default. The shared telemetry base reads
that scalar map to resolve the database identifier in `MonitoringSource`, replacing repeated
per-tile enrichment. Tables and line legends display only `MonitoringDatabaseName` for database
identity; raw database IDs and source strings are removed from the visual results.
Queries still group and join on canonical source keys, and the scope selector retains canonical
database IDs internally. The dropdown label is **not** automatically a KQL parameter value;
the hidden map remains necessary for friendly labels in All-database results.
Source resolution handles qualified database references and `database.table` names. When
`withsource` emits only `WarehouseExecutions` for the default database, it uses `current_database()`
rather than losing that database's identity.
Duplicate friendly names can look identical; inspect the scope query's
results in the editor when disambiguation is necessary.

This deliberately does **not** make `.show databases` a dashboard base query or prefix every
tile with a management command. Management-base-query result cascading and dashboard-filter
arguments in management requests are not assumed to be available. The metadata query has no
dashboard arguments; normal telemetry queries retain their existing filters and base-query binding.
No persistent function or writable database is needed.

Keep the name-map parameter hidden, **Default value: query result**, **Select all: off**, and
**Automatically reset: on**. Do not save an evaluated JSON map as a fixed default.
Metadata-query failures must be investigated, not replaced with an empty map.
If metadata has no label for an observed source, its full database ID (or original source string)
is displayed instead. Reload the dashboard after adding or renaming databases if labels are stale.
The map uses the metadata visible to the current viewer, not a complete Eventhouse inventory.

For an existing function-dependent copy of this template, export its customizations, replace it
with this updated JSON, then add/select its monitoring database and save the connection default again.
The former function setup script is no longer needed; do not run `.create-or-alter function`
against a read-only monitoring database.

#### Interactive investigation

1. Select **Monitoring scope**, **Item**, and a UTC **Time range**.
   The Item dropdown shows full IDs observed in that scope during the **last 30 days relative
   to now**. It resets when scope/connection changes, not when brushing time. It is not an
   inventory; paste an absent ID into **Item ID override**. The override wins over the dropdown.
   Item table cross-filters and drillthrough also set this override; clear it to use Item again.
2. On **Overview**, point-select an outcome in **Execution outcomes** to filter the cards and
   tables. Drag across its time axis to change the global time range. The outcome chart ignores
   its own Outcome filter so other outcomes remain selectable.
3. On **Performance**, select **Rank by** (duration, recorded CPU, or item CPU share) and
   **Top N** (10/25/50). Metrics lead the execution table; full item/operation IDs remain available.
   **CPU share** divides an execution's CPU by all valid recorded CPU for its database/item in the
   selected time range, **before** Outcome/Duration band/Minimum duration filters or Top N.
   Zero/missing denominators produce no ratio, not a misleading zero. CPU is not CUs or billing.
4. Point-select a duration band to narrow the explorer, or drag the P50/P95 trend to zoom time.
   **Duration band** and **Minimum duration (s)** also filter Overview cards/tables.
   The histogram ignores its own band filter, but honors Outcome and Minimum duration.
   Zero minimum includes missing/negative durations; a positive minimum excludes them.
   Missing/negative durations have a separate band and never count as fast executions.
5. Right-click an **Items needing attention** row to investigate that item on Performance or
   Reliability. Right-click an execution row to open **Diagnostics** with its operation and SQL
   connection IDs. Right-click a busy-connection summary to open its timeline; the intentionally
   blank `OperationId` column clears any previous execution selection.
   **CompletedUtc** comes from `OperationEndTime`; time filtering/brushes use `Timestamp`
   (record generation), not an execution-overlap test. Historical overlap analysis is now on
   Diagnostics and still covers at most six hours of completed executions.

Use the parameter controls to restore **Outcome: All**, **Duration band: All**, and
**Minimum duration: 0** when removing explorer filters. Restore Time range after a brush.
Clear Item ID override, Operation ID, SQL connection ID and expected IDs before investigating another scope.

The Performance cards/trend/explorer and Overview cards/tables share the explorer filters.
Reliability, Workload, Diagnostics, and historical latency comparisons deliberately **ignore**
those filters; they retain scope/item selection and their documented windows. Rank/Top N
affect the execution explorer and its ranked bar/scatter companions. The histogram and outcome chart are context charts as
described above. A filter selection can persist when navigating between pages.

**Coverage and telemetry freshness** distinguishes no telemetry in the selected window from
records excluded by explorer filters. It reports exact valid-duration/unknown-status counts.
Its latest-record check looks back 30 days relative to **now**, independent of historical
selection and explorer filters. "No record in last 15 minutes" can mean an idle warehouse:
it is not proof of an outage, ingestion failure, or dashboard refresh failure.
Record age is rounded to one decimal minute and also displayed in minutes/hours/days.
Latency and failure regressions separately report no comparison-window telemetry, insufficient
comparable samples, or no qualifying regressions. They show comparison boundaries and first/last
observed sample times; these are **not** a monitoring-enabled timestamp or proof of continuous coverage.
The five-minute exclusion, selected end, scope and item filters can explain missing comparisons.
No baseline is automatically shortened. Successful executions are grouped by operation name,
**not** a SQL fingerprint; investigate comparable SQL in Query Insights before diagnosing a regression.

#### Connection, caller and optional display enrichment

**Connection timeline - observed completed executions** uses **SQL connection ID**, scope/item
and the selected generation-time range, but deliberately ignores **Operation ID** and explorer
filters. **Selected execution** uses Operation ID and ignores SQL connection ID. Both report explicit
guidance when no selection or matching rows exist. Timeline rows are ordered by `OperationStartTime`;
right-click a real row to investigate that execution. Widen time when appropriate: retention,
late records, running queries and omitted front-end-only statements mean this is not complete
session history or a live-connection count. From All, choose a specific database first when
investigating replicated/duplicate identifiers.

**CpuToElapsedRatio** is available in the explorer and execution/connection details only when
`DurationMs > 0` and `CpuTimeMs >= 0`; otherwise it is null. It is descriptive, not a way to
identify locking, queuing, remote-storage waits, efficiency or a query's degree of parallelism.

Caller configuration is explicit because the documented `Identity` field does not guarantee
particular claim keys or nesting:

1. On Diagnostics, inspect **Identity structure - verify caller configuration locally** for
   representative records. It shows identity type, keys, complete claims and the current extraction
   result. Claims can contain personal information: retain existing permissions and avoid
   unnecessary exports/sharing.
2. Set **Caller claim JSONPath** to a locally verified path returning a nonempty string, for
   example `$.verifiedCaller` only if that field actually exists and represents the intended caller.
   No UPN, object-ID or app-ID field is presumed; a client application ID need not identify the caller.
3. Default **`$` means Not configured**. Reset to `$` to disable caller extraction; do not use
   an empty/invalid path. Missing/empty/non-string claims are labeled explicitly. Malformed query
   configuration/errors should be investigated, not replaced with guessed identities.

`Caller` appears after the main metrics; full IDs remain available. The Workload attribution
table also retains the full-claims fingerprint, which is **not** a stable user ID and may vary
between records for the same caller. Customer claim semantics cannot be verified without
representative tenant data; the template does not invent them.

For optional friendly item names, edit **Manage > Base queries > _ItemLabels**:

```kusto
datatable(MonitoringDatabaseId:string, ItemId:string, ItemDisplayName:string)[]
```

Add customer-owned rows keyed by database ID and item ID, using metadata's `DatabaseName` ID,
not the friendly database label. The empty table is a valid no-mapping default. This is an
in-query literal, not a persistent lookup table or write operation. Names are display labels
only, never replacements for full item IDs or authorization boundaries. A workspace name is
not an item name; maintain labels when items are renamed. Edit the literal rows and retain
the base query's leading/trailing whitespace normalization.

The shared base collapses duplicate mapping keys before lookup so they cannot multiply
execution counts. Conflicting/blank names are explicit label errors, and **Coverage and telemetry
freshness** reports invalid rows/conflicting keys. Fix those entries rather than treating an
error label as a resolved item name. With no mapping the table says **Not configured** and the
Item dropdown retains the item-kind/full-ID label.

#### Optional logarithmic duration view

The existing linear P50/P95 trend remains unchanged. Below it, **Optional duration trend -
logarithmic** offers a positive-axis rendering with the same explorer filters and time brush.
Percentiles still include all valid zero durations: only **computed percentile points at or
below zero** are omitted from the log rendering. There is no fabricated epsilon, outlier cap
or zero-filled missing bucket.

The adjacent **Duration bucket coverage** table exposes per-bucket valid, zero and invalid
duration counts, original P50/P95 values, sample-guard status and explicit log-omission flags.
Use it to distinguish a hidden zero percentile from missing telemetry. A long individual query
does not necessarily determine its bucket's P95, and meeting the sample guard is not a
statistical-confidence guarantee.

#### Visual summaries and retained details

The 61 tiles use native visuals from the [supported-visuals list](https://learn.microsoft.com/en-us/fabric/real-time-intelligence/dashboard-supported-visuals).
Summary charts sit alongside or above their detailed tables; optional companions appear lower
on each page. Full execution, connection and item identifiers remain available in the tables.
Overview preserves the manually adjusted three-row header: a native Markdown title,
subtitle/UTC and interaction instructions share one wide tile; a separate
[vector icon](./Monitoring/images/warehouse-monitoring-icon.svg) sits to the left.
The icon uses a tightly fitted, centered vector canvas, a 192-by-108 intrinsic display size
and stronger strokes. Fabric's Markdown image rule scales it down to the available width;
the wider image canvas brings its center closer to the icon tile's center.
Its tile occupies three columns; the adjacent text tile occupies the remaining 21 columns.
This avoids shrinking the icon into the previous narrow tile while keeping the same header
height. SVG centering controls the artwork within the image, not the Markdown tile's padding.
Overview data tiles follow the manual export's layout. Detail-page layouts and all
queries/interactions, parameters and template connection settings remain unchanged.
The original [PNG banner](./Monitoring/images/warehouse-monitoring-header.png)
is retained but no longer used by the dashboard.
**Push the SVG icon to GitHub `main` before importing the dashboard.** Its Markdown tile uses:
`https://raw.githubusercontent.com/tiagobalabuch/MSFabric/main/Warehouse/Monitoring/images/warehouse-monitoring-icon.svg?v=3`.
The query suffix separates this larger version from previously cached image requests;
it does not publish local changes. Push both the SVG and dashboard updates.
GFM `![alt](URL)` syntax does not specify image dimensions or centering. The template controls
these through the SVG canvas and tile geometry, not raw HTML alignment or inline-style hacks.
Verify that URL displays the icon directly for dashboard viewers and that Fabric renders the
SVG. The title and instructions do not depend on the image loading. A local/session path or
a raw GitHub URL returning 404 cannot render in Fabric. For a private repository or blocked
GitHub access, use approved viewer-accessible HTTPS hosting and replace the URL in the tile.
The template does not upload or publish the image automatically.
Its existing coverage summary sits directly below the four primary KPI cards; freshness keeps
its independent 30-day lookback and explicit no-record handling. The four analytical pages
start with visuals instead of page-wide banners; relevant caveats remain in tile titles,
descriptions and the Diagnostics investigation guide. No additional freshness query is added.

| Page | Visual changes |
|---|---|
| Overview | Compact execution counts, stacked duration distribution, coverage summary cards and a ranked execution bar companion. Existing sample-aware success/failure/P95 cards remain. |
| Performance | Labeled linear/log duration axes, duration-sample count columns, ranked duration-versus-CPU scatter and a latency-regression bar companion. Coverage and bucket-detail tables remain. |
| Reliability | Horizontal bars for query-event SLO versus configured target, new errors and cancellation percentage; stacked recorded-CPU outcomes and a failure-regression bar companion. Original diagnostic detail tables remain. |
| Workload | Absolute stacked operation mix, optional 100% composition, top-20 caller/claims CPU bars, UTC weekday/hour heatmap, observed/expected anomaly chart and optional stacked-area CPU composition. Per-item details remain. |
| Diagnostics | Generation-delay bars, optional connection Time pivot and a Query Insights handoff guide. Execution, connection, identity, expected-item and data-quality tables remain. |

Interpret the new summaries carefully:

- **SLO bars** compare successful-within-threshold percentage with the current configured
  target. Counts, sample status and the **uncapped** error budget remain in details; this is
  a query-event SLO, not uptime. Relative blue table shading is magnitude, not a health threshold.
- **Operation composition** uses the same underlying counts as the absolute chart.
  A 100% display hides volume. Recorded CPU bars split valid nonnegative CPU into
  failed/canceled and **remaining outcomes**, which includes unknown statuses. Neither split
  nor the CPU area chart measures waste, CUs, utilization or billing.
- **Heatmap** cells count raw records across the selected scope/items, not averages of
  per-item summaries. Rows are ordered by UTC weekday (Sunday first), hours by 00-23.
  Missing cells are unobserved, not proven zero. Use the retained per-item table to investigate.
- **Anomaly chart** shows the surrounding recent 24-hour model context and observed-count
  markers at flagged points. Its existing independent 14-day model, sample guards and
  zero-filled modeling buckets remain: modeled zeros do not prove inactivity or uninterrupted
  telemetry. The findings table retains scores and observed-history context.
- **Scatter** uses the explorer's Rank by/Top N cohort, then excludes records without valid
  elapsed/CPU values. It can therefore show fewer points than the table; overlapping points
  can conceal records. It describes correlation, not causes of delays. Outcome selection and
  execution/connection drillthrough use the existing parameters.
- **Numeric KPI pilots** are neutral Number companions for success percentage and P95
  seconds. Values are suppressed below Minimum samples; they have no static health zones.
  The original sample-aware cards remain authoritative for dynamic targets, units and
  no-data explanations. A numeric value is not a telemetry-freshness guarantee.
- **Time pivot** is an optional native view of observed completed connection events with
  available start timestamps. It ignores Operation ID like the connection table; no spans,
  parent-child relationships or live sessions are fabricated. Availability/fallback depends
  on the tenant's visual support. The connection table remains the reliable detailed view.

Table formatting uses actual output columns: outcome/count warnings and relative numeric
shading, with rounded display values. Charts label units and use stable P50/P95/threshold
colors. Generation-delay bars retain negative values and a zero reference; delay is record
generation relative to completion, not ingestion latency.

After importing, verify the updated SVG icon loads and the combined text tile fits at the viewer's window
size without internal scrollbars. If text wraps or clips, increase the affected row's height in
Edit mode and move the rows below it accordingly.
Verify axis order/units, legends, chart selections and right-click
drillthrough in Fabric with a representative viewer. Test no records, limited samples,
zero durations, missing caller configuration and a selected connection. Check KPI and
Time pivot availability in that tenant; retain their primary-card/table companions if the
optional visuals are unavailable. No custom visuals, writes, identity changes or cache
changes are required.

#### Thresholds and optional alerts

Configure these controls on **Reliability**; their values also govern the relevant Overview
and Performance displays:

| Control | Default | Meaning |
|---|---|---|
| Slow threshold (s) | 10 | P95/slow-count warning strictly above this duration; succeeded executions at the boundary meet the SLO. |
| Failure warning (%) | 5 | Selected-window failure percentage at or above this value. |
| Success target (%) | 99 | Success-card target and successful-within-threshold query-event SLO target, not uptime. |
| Minimum samples | 30 | Guard for display warnings and numeric alert flags; valid-duration count for P95, total count for failure/success. Not a statistical-confidence guarantee. |

Cards use amber for limited samples and red for sample-eligible threshold breaches; blue is
informational, not a health guarantee. Subsecond P95s use milliseconds. Historical regression
rules are unchanged: latency needs 30 recent/100 baseline successful valid durations, at least
2x P95 and a one-second increase; failure regression retains its separate 20/100 sample rule.
These comparisons are not silently changed when tuning selected-window display thresholds.

**Threshold checks - numeric alert measures** exposes `FailurePct`, `P95Seconds`, sample
counts, and sample-gated numeric `FailureAlert` / `DurationAlert` flags (0/1) per database/item.
It honors scope, item and selected time, but ignores explorer filters. No observed item means
no row, not a zero-failure result. Unknown statuses are counted explicitly; a zero flag is not
a completeness or health guarantee.

Optional customer-managed Activator setup:

1. Connect the dashboard and verify the numeric measures with a representative viewer.
2. Choose a **predefined rolling Time range**, not a custom start/end range, and confirm the
   query still uses the predefined `_startTime` / `_endTime` parameters.
3. From the numeric-measures tile, configure an alert on `FailureAlert > 0` or `DurationAlert > 0`.
   Select the relevant database/item grouping and independently verify alert permissions and
   parameter support. Do not alert on the formatted `Value` text from a scorecard.
4. Choose evaluation cadence, repeat/suppression behavior, and Teams/email destinations in
   Activator. Test delayed records, idle periods and insufficient samples. Alert delivery,
   missing-data detection, and stale-data alerts require separate customer configuration.

This template creates **no Activator resource**, writes no telemetry, and provisions no database
objects. Identity, caching and automatic-refresh settings are unchanged. Base queries centralize
logic; they do not guarantee shared computation or cached results after parameter changes.
SQL-text search/fingerprinting, storage-cache diagnostics, capacity attribution and writable
rollups are intentionally absent because this telemetry/design does not supply them.

#### Scope, source identity, and time windows

- **Monitoring connection** establishes the Eventhouse query context. **Monitoring scope** is a result filter,
  not another connection and not an authorization boundary. Filtering to one source does not
  guarantee that only that database is resolved or checked for permissions.
- The base queries, all tiles, metadata lookups, and item discovery use the **same Monitoring connection data-source
  parameter**. Preserve this binding when editing: dashboard base queries cannot use a different
  data source from their consumers.
- Scope choices come from **database metadata**, using canonical database IDs and friendly labels.
  Item choices remain **observed-item discovery over the last 30 days**, not an item inventory.
  Neither query filters itself by the selected item; time brushing does not reset either selector.
  Query failures are not converted into successful empty lists.
- Overall cards, outcomes, and duration distributions aggregate underlying records across
  the selected scope. They do not average per-database percentages or percentiles.
- Item-level summaries, regressions, anomaly models, joins, and connection/CPU attribution
  keep `MonitoringSource` in their internal keys. Tables show the database name alongside full
  item/operation IDs; line legends use the database name and item ID.
- Use **Monitoring scope** to filter by source; the raw source-column cross-filter is no longer
  exposed. Execution drill-through uses full operation/item IDs within the current scope.
  When starting from All, the operation ID identifies the execution; select a specific scope
  first if investigating duplicate/replicated operation records. Item names remain optional
  display labels and never replace item identifiers.
- In **Items needing attention**, `DurationSamples` is the exact number of records with
  non-negative `DurationMs` for that source/item in the selected range. `DataQuality` replaces
  the old **Evidence** column: it flags unknown execution statuses, no valid durations, or
  fewer valid durations than **Minimum samples** (default 30). **No sample-size warning** only
  means that this guard is met and there are no unknown statuses; it is not a health or
  confidence guarantee. It also flags items with any failure/cancellation, even below the
  separate percentage-warning threshold.
- The raw base query has **no time or scope filter**. **_SelectedWarehouseExecutions** applies
  scope/effective item and normalizes supported telemetry fields, but deliberately has no time
  filter. **_ExplorerExecutions** adds selected time and explorer filters. Discovery uses the
  raw base, not these filtered bases. Scope metadata is independent of telemetry altogether.
  The existing one-hour/24-hour
  regression windows, seven-day error baseline, 14-day anomaly history, and bounded overlap
  are preserved, rather than being clipped to a short dashboard time selection.
- **Expected-item checks require one selected Monitoring scope.** Enter only item GUIDs
  expected in that source. All/no expectations produces an explicit configuration message
  instead of misleading missing-item results. With no explicit expected list it uses the
  effective selected/override item. The check still uses a 24-hour last-record
  lookback and a 30-minute completion window; missing telemetry is not proof of an outage.

Adding databases increases query work; the base query centralizes maintenance, not shared result
caching across tiles. Monitor refresh latency and capacity use. Wildcard discovery cannot detect
an intended database whose name no longer matches, and no records does not establish health.
If an exact allowlist or complete item-level zero-activity inventory is required, use a separately
managed source configuration instead of relying on the naming wildcard and observed item records.

#### Verify the installation

Run these **separately in a dashboard tile's query editor** after connecting.
The dashboard supplies `['_WarehouseExecutions']`; that name is not a stored database function
and is not available in a standalone KQL Queryset.

First run the metadata request above directly in a tile. It must return one row with a JSON
object in `DatabaseNames`. Then confirm **Monitoring scope** shows friendly database names
and detail tables show `MonitoringDatabaseName` without raw database/source columns.
If labels are missing, inspect **Manage > Parameters > Database names (automatic)** and its
query result before investigating the telemetry query.

```kusto
['_WarehouseExecutions']
| where Timestamp >= ago(1h) and Timestamp < now()
| summarize Executions = count(), LastRecord = max(Timestamp) by MonitoringSource
| order by MonitoringSource asc
```

```kusto
['_WarehouseExecutions']
| where Timestamp >= ago(1h) and Timestamp < now()
| project MonitoringSource, WorkspaceId, ItemId, OperationId, Timestamp
| take 20
```

Compare source counts with the underlying databases over the same fixed UTC start/end values.
In Fabric, verify All versus a single scope, a source-specific Diagnostics drill-through, and the
expected-item configuration message when All is selected. Test a short time range against the
regression/anomaly pages to ensure their documented longer baselines remain available.
Confirm raw source IDs are absent from tables and line legends, and that **Items needing attention**
shows an exact `DurationSamples` count and a readable `DataQuality` explanation.
Verify item choices change with scope; Item ID override wins until cleared. Point-select outcomes
and duration bands, brush time, test all three explorer rankings and Top N limits, then clear the
filters. Check that brushing does not reset Item and that explorer filters do not alter regression
baselines or numeric alert checks. Test no-data/filtered-out windows, insufficient samples, exact
threshold boundaries, historical selections, zero CPU denominators, and both drillthrough paths.
Also verify empty/idle databases appear in metadata scope choices when their names match both
configured policies. Test connection drillthrough after selecting an unrelated operation: it must
clear that operation, while selecting an execution within the timeline must populate it again.
Verify zero durations remain in percentile calculations and are reported in bucket coverage,
with only zero percentile points omitted from the log rendering. Configure caller extraction
only after inspecting actual claims locally. Test absent/non-string claims and empty, duplicate,
conflicting and invalid item mappings without changing execution counts.
No matching tables, incompatible schemas, or denied access should be investigated as setup/query
issues, not treated as a healthy empty workload.

Local JSON-schema, dependency, and KQL checks do not replace a Fabric import/run test.
Each query definition must have exactly one owning reference across tiles, base queries,
and query-backed parameters. Tiles displaying identical KQL still need separate query IDs;
sharing a query ID causes **Replace with file** to reject the dashboard.
In particular, verify the metadata query-result default initializes after import, changes with
**Monitoring connection**, and propagates metadata errors visibly. The automatic-name parameter bridge
has not been live-validated in Fabric.

References: [Cross-database queries and wildcards](https://learn.microsoft.com/en-us/kusto/query/cross-cluster-or-database-queries?view=microsoft-fabric)
and [Dashboard base queries](https://learn.microsoft.com/en-us/azure/data-explorer/base-query).
Also see [Dashboard interactions](https://learn.microsoft.com/en-us/fabric/real-time-intelligence/dashboard-interactions)
and [Activator from Real-Time Dashboards](https://learn.microsoft.com/en-us/fabric/real-time-intelligence/data-activator/ingestion/ingestion-realtime-dashboards).
