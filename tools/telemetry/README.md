# OpenRC statistics dashboard

One local, read-only HTML page brings together player and fleet statistics from the live [telemetry receiver](../../services/telemetry/README.md), release downloads, GitHub visits, clones, stars, referrers and releases from the [GitHub history archive](../analytics/README.md), website visitors and download requests from Google Analytics 4, and receiver health.

**Operator-only.** Player cells share sessions and use a session-day floor, and GitHub traffic is owner-only data, so the page must not be published, uploaded or committed. It is written to a local directory (`U:\OpenRC\telemetry-dashboard\` when `U:` exists, otherwise `%LOCALAPPDATA%\OpenRCsimulator\telemetry-dashboard\`); `--out` inside the repository is refused. The page makes no network requests.

## Use

```powershell
$env:OPENRC_TELEMETRY_SSH = "root@<proxmox-node>"          # host that runs the receiver container
$env:OPENRC_TELEMETRY_SSH_KEY = "$HOME\.ssh\<identity>"
python tools/telemetry/dashboard.py fetch                  # receiver snapshot + GitHub collection, render, open
python tools/telemetry/dashboard.py fetch --days 60 --weeks 8 --floor 22
python tools/telemetry/dashboard.py render --snapshot U:\OpenRC\telemetry-dashboard\dashboard.snapshot.json
```

`fetch` pipes [`snapshot.py`](snapshot.py) over SSH into `pct exec <ct>` (default container `404`; `--ct ''` runs on the SSH host itself). Inside, it runs as user `telemetry` with the deployed venv from `/opt/openrc-telemetry/current/services/telemetry`, exporting only the `OPENRC_TELEMETRY_*` lines of `/etc/openrc-telemetry/env` (tokens stay out; override paths with `--remote-root` / `--remote-env`). Nothing is installed or changed on the receiver, and the snapshot refuses to run (exit 3) unless both databases already exist. Receiver host and deployment details live in the operations repository.

Then `fetch` runs the GitHub history tool's `collect` on its archive (`%LOCALAPPDATA%\OpenRCsimulator\analytics`, or `--downloads-dir` / `OPENRC_ANALYTICS_DIR`; read-only GitHub API through the existing `gh` login; skip with `--no-download-collect`) and reads the archive read-only. The daily task keeps that archive growing without the dashboard.

Last, `fetch` reads the website's GA4 reports for the same `--days` window through [`ga4.py`](ga4.py) when a Google credential is configured (skip with `--no-ga4`); see [Website (GA4)](#website-ga4).

The snapshot reads receiver status, counters and aggregates. Weekly and [monthly](../../docs/plans/telemetry/data-contract.md#monthly-fleet) tables apply the same disclosure floor inside the receiver (default 22, private minimum 12 session-days). No session or batch identifier, raw body, daily vehicle cell or address leaves the receiver. The operator-only `<page>.snapshot.json` is saved beside the page.

The unattended snapshot uses 22 too. For a more detailed private view, request `fetch --floor 12`. The renderer refuses snapshots below 12, inconsistent report floors and disclosed cells below the snapshot floor. Fetch again to apply a new threshold. Existing HTML retains its original disclosure level. Keep all copies private. The dashboard settings do not change receiver publication or field qualification.

## Tabs

| Tab | Content and source |
| --- | --- |
| Overview | Accepted batches, most recent receipt, disclosed session-days and monthly vehicle time. Hollow points mark provisional days. Expand source checks for freshness. Connected sources show seven-day sums with period, time zone, observation and coverage. Weekly changes require complete, comparable periods. GA4 comparisons end before its provisional processing window |
| Players | Starts with the newest disclosed week and release unless a saved selection applies. The selector also lists weeks with no disclosed rows. Missing categories can be below the floor. Cadence charts show observed time, excluded gaps, FPS estimate and slow intervals. Error rows show occurrences and the first and last disclosed weeks |
| Fleet | Open `#fleet` for the current and previous UTC calendar months, independent of `--days` and `--weeks`. Choose a month and release series. Models are ranked by active time across compatible releases. Activity and frame cadence use separate groups. Scroll wide tables horizontally for more metrics. Older snapshots require a fresh fetch |
| Hardware | Open `#hardware` for monthly hardware and settings across compatible releases, monthly steady flight by release and weekly views. Schema 4 adds GPU models, CPU series, memory, display and render workload categories. Automatic graphics at the 1080p window class has separate GPU generation and model tables split by frame pacing. Expand the tables for exposure, FPS and frame interval histograms |
| Pilot experience | Open `#pilot` for weekly [schema 3 and 4 milestones](../../docs/plans/telemetry/data-contract.md#pilot-experience) by release. Follow one runway attempt through 30 s, two minutes, landing and another takeoff. Shorter successful flights count in the all-duration landing rate. Separate tables cover first aircraft and initial input. Missing steps cannot establish abandonment |
| Countries and languages | Open `#audience` for [IP-based country estimate, initial interface and system languages](../../docs/plans/telemetry/data-contract.md#countries-and-languages) by release and week. The denominator includes unresolved lookups. VPNs and proxies can change the apparent country. A grouped row can include the unknown category. Country names expand locally from ISO codes in supporting browsers. Only English and Spanish currently offer telemetry. Keep website and download analytics separate |
| Releases | Cumulative package counters near 24 h, 72 h and seven days, including the actual collection age and package count. Flight comparisons prefer covered closed ISO weeks at the same release age with a shared disclosed cohort. The view labels both ages separately for start dates up to two days apart |
| Downloads | Package counters by release and platform, matched increases by collection end day and the original observation intervals. Long or partial intervals remain in the interval table |
| GitHub | Stars, forks, watchers, open issues; page views and unique visitors, clones and unique cloners per day (archived beyond GitHub's 14 days); stars over time; releases with dates and downloads; top referrers and popular pages (GitHub's 14-day window) |
| Website | GA4, published host only. Shows local reporting days and their provisional status, aggregate coverage limitations, tracked-user conversion by source, device and OS, and the automatic/manual and phone hand-off breakdowns when their dimensions are registered. Includes the property setup checklist |
| Receiver | Health tiles, ingest outcomes and refusal details, and daily rollup coverage by release. Coverage distinguishes unknown, pending, overdue, missed, and a verified rollup with no accepted batches for that release |

Monthly hardware uses the same completed UTC days as Fleet. The mix pools v0.3.0–v0.7.x and v4.0.x, whose window classes use pixel area. The older v0.2.x 16∶9 classifier stays separate. The v0.8.x and v0.9.x releases form their own schema 4 group. Other stable releases stand alone pending compatibility review. Each category uses the largest daily release count before adding days, so the mix can undercount observations. Measured flight time stays with its own release. Older snapshots can show weekly hardware only. The dashboard never reconstructs a computer from independent categories. The [telemetry plan](../../docs/plans/telemetry.md#telem-29) describes the scope and limits.

**Alerts.** Critical: suspend-all, raw row past 48 h, `storage_unavailable`, a day with telemetry traffic never rolled up. Warning: rollup overdue (with the command and hours left), raw age near 48 h, suspended releases, `rejected:unapproved_release`, `rate_limited`, no batch in 24 h, a failed GitHub collection, counters older than 12 h.

**Reading the numbers.** Session-day observations use temporary tokens and can appear in several categories. The headline uses the largest disclosed cell as a lower bound, and `≥` marks lower bounds throughout. The renderer withholds combined rows from legacy snapshots. FPS is a render-cadence estimate limited by VSync or the FPS cap ([insights notes](../../services/telemetry/README.md#weekly-insights-telem-1617)). Cumulative GitHub downloads include repeats and automation. Daily increases use the UTC date of the later collection. Gaps and changed asset sets can make those increases partial. Clones are mostly automated. Historical stars use the date of starring for accounts that still star the repository. Public collection refreshes the current total and leaves the authenticated series dated separately. The dashboard shows snapshot age and warns after an hour.

Line charts leave gaps at unavailable values and use hollow points for provisional observations. Their data tables show an observed zero explicitly. Release activity can guide a controlled flight replay. The release panel reports the actual eligible weeks and coverage before making field data available side by side.

## Website (GA4)

For an existing property, run `python tools/telemetry/ga4_setup.py plan --property <ID>` with the dashboard's read credential. To register missing definitions, an operator with property Editor access runs `apply --property <ID>` with a separate, short-lived `OPENRC_GA4_SETUP_ACCESS_TOKEN` carrying `analytics.edit`. The tool checks the published stream and existing settings and keeps a private local receipt for reconciliation. Retain this receipt directory across retries. Apply changes reporting prospectively.

The public site reports to GA4 destination `G-4Z11DSB2BV` ([site analytics](../../site/README.md#website-analytics-web-12)). `ga4.py` reads aggregate reports from the [GA4 Data API](https://developers.google.com/analytics/devguides/reporting/data/v1) with the `analytics.readonly` scope; it writes nothing to Google. One-time setup with a service account:

1. In a Google Cloud project, enable the **Google Analytics Data API** (and the **Google Analytics Admin API** if the property ID should be found automatically).
2. Create a service account, add a JSON key, and store it **outside the repository** (for example `%APPDATA%\OpenRCsimulator\ga4-key.json`). A key inside the repository is refused.
3. In Google Analytics → Admin → Property access management, add the service account's e-mail with the **Viewer** role.
4. Set the environment and run `fetch` as usual:

```powershell
$env:OPENRC_GA4_CREDENTIALS = "$env:APPDATA\OpenRCsimulator\ga4-key.json"
$env:OPENRC_GA4_PROPERTY = "<numeric property ID>"   # Admin → Property details; optional with the Admin API
python tools/telemetry/dashboard.py fetch
```

**With your own Google login instead (current owner setup).** Create an OAuth client in the same Cloud project (type *Desktop app*, or *Web application* with `http://localhost:8085/` under Authorized redirect URIs), download its JSON outside the repository, enable both APIs, then consent once in the browser:

```powershell
python tools/telemetry/ga4.py login --client-secret "$HOME\.config\openrc\ga4-client.json"   # writes ~/.config/openrc/ga4-user.json
$env:OPENRC_GA4_CREDENTIALS = "$HOME\.config\openrc\ga4-user.json"
python tools/telemetry/ga4.py check                      # one-line summary; prints the property ID if discovered
python tools/telemetry/dashboard.py render --snapshot <saved snapshot> --ga4   # refresh only the Website data
```

`login` uses a loopback redirect with PKCE and asks only for `analytics.readonly`. A consent screen in *Testing* mode lists the account as a test user; Google may then expire the refresh token after seven days, so publish the consent screen (no verification is needed for personal use) or rerun `login`. Install `tzdata` where Python lacks IANA time zones (Windows), or the tab falls back to UTC days.

The login saves credentials by atomically replacing a private file in the destination directory. POSIX uses owner-only mode `0600`. Windows uses a protected ACL for the current account and requires a volume with persistent ACL support, such as NTFS. Choose a destination directory whose contents untrusted users cannot replace. An existing target is replaced with the new permissions.

Signing a service-account key needs the `cryptography` package. Alternatives without it: an application-default user login file (`authorized_user`, as written by `login` or Google's [Data API quickstart](https://developers.google.com/analytics/devguides/reporting/data/v1/quickstart-client-libraries); a `quota_project_id` in it is sent as `x-goog-user-project`) named by `OPENRC_GA4_CREDENTIALS` or `GOOGLE_APPLICATION_CREDENTIALS`, or a ready token in `OPENRC_GA4_ACCESS_TOKEN`. gcloud's default login file is never used implicitly. `--ga4-credentials` wins over a token in the environment, and `--ga4-property` over `OPENRC_GA4_PROPERTY`. Without the property ID, `fetch` searches the visible properties for the web stream with the site's measurement ID and prints the ID to set.

Every report is filtered to `hostName = bultodepapas.github.io`, so local previews (before WEB-18) are excluded; realtime users are not filtered. The *Property setup* panel reads data retention and key events through the Admin API, and registered dimensions through the Data API metadata. It checks them against [WEB-17](../../docs/plans/website-analytics.md). An expired or revoked login reports how to run `ga4.py login` again.

Days follow the property's reporting time zone, not UTC: a first minimal report reads the zone, and every report then uses the same explicit dates. If Python cannot load the zone (Windows without the `tzdata` package), the tab says it fell back to UTC days. Platform, source, release and Web Vitals breakdowns need event-scoped custom dimensions `download_platform`, `download_source`, `release_version`, `metric_name` and `metric_rating` registered in Admin → Custom definitions; GA4 reports them only from registration onwards, and the tab says which are missing. A failed collection keeps the rest of the page and raises a warning alert; one failed report leaves the others.

## Test

```powershell
$env:OPENRC_DASHBOARD_DEMO = "U:\OpenRC\telemetry-dashboard-demo"   # optional: keep the synthetic demo page
python -m unittest tools/telemetry/test_dashboard.py                 # needs services/telemetry/requirements.txt
python -m unittest tools/telemetry/test_ga4.py                       # standard library; signing test uses cryptography
```

`test_ga4.py` runs the collector against a fake Data/Admin API: report bodies, property discovery, missing custom dimensions, per-report failures, token exchange for both credential types and a verified RS256 assertion. Python 3.12 is required (`dashboard.py` uses its f-string syntax).

The test seeds a receiver database through the real ingest and rollup paths and a GitHub archive through the history tool's own storage functions, then checks the snapshot (no identifiers, small cells combined, missing databases refused), coverage states, alerts, every tab and escaping. The telemetry contracts workflow runs it.

## Private field assessment

For field qualification, collect a private snapshot with `--floor 22 --days 42 --weeks 6`. Use `cohort_readiness.py <private-snapshot> --release <tag> --start-week <YYYY-Www> --weeks 4 --isolated-from YYYY-MM-DD --isolated-through YYYY-MM-DD` with the receiver dependencies. Supply only full UTC days covered by [lab isolation receipts](deploy/README.md#lab-client-isolation), inclusive. Omit both dates for diagnostics. Unverified isolation or a floor below 22 prevents qualification. It checks consecutive closed weeks, seven daily receipts, complete rollups and the predeclared disclosure floor. Exit 1 means the requested observation needs more evidence. Volunteer enrollment, exclusion records, hardware results and a controlled replay belong with the operator's study record. [Field qualification](../../docs/plans/telemetry.md)
