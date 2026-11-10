# Shodan Sync Report

Checks every organization in a runZero account for a **recurring Shodan sync task** and writes the
result to an Excel workbook.

| Column A | Column B |
| --- | --- |
| Organization name | `Yes` if the org has a recurring Shodan sync defined, otherwise `No` |

If an org's tasks can't be read, column B says `Error` and a warning is printed.

## How it works

1. `GET /account/orgs`: lists organizations. Inactive orgs are skipped unless `INCLUDE_INACTIVE_ORGS = True`.
2. `GET /org/tasks?_oid=<org_id>&search=recur:t`: lists each org's recurring tasks.
3. A task counts as a Shodan sync when either:
   - `source_id` is `15` (Shodan). This catches Shodan integration tasks whether they run from the
     cloud (type `connector`, where `params.probes` is removed) or on an Explorer.
   - `shodan` is in `params.probes`. This catches scan tasks that use the Shodan probe.

   Canceled task definitions are ignored.

## Requirements

- Python 3.9+ with `requests` and `openpyxl` (both are in the shared `runZero_Scripts/.venv`)
- An **Account API key** (`CT...`)

## Usage

```sh
source ../../.venv/bin/activate
export RUNZERO_ACCOUNT_TOKEN=CT...
python3 ShodanSyncReport.py
```

By default the workbook is saved to `~/Downloads/shodan_sync_report_<timestamp>.xlsx`. To use a
different path, set `OUTPUT_FILE` in the settings block. For a self-hosted console, set
`RUNZERO_BASE_URL` (for example `https://runzero.example.com/api/v1.0`).
