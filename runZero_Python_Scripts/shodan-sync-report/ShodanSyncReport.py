#!/usr/bin/env python3
"""Report which organizations in a runZero account have a recurring Shodan sync task.

Lists organizations via GET /api/v1.0/account/orgs, then for each org pulls its recurring
tasks via GET /api/v1.0/org/tasks?_oid=<org_id>&search=recur:t. A task counts as a Shodan
sync when its source_id is Shodan (integration tasks, cloud or Explorer-run) or "shodan"
is one of the probes in its params (Shodan probe in a scan task).

Writes an Excel workbook:
    Column A  Organization name
    Column B  Yes / No - has a recurring Shodan sync task defined

Requires an account API key (CT...). Set RUNZERO_ACCOUNT_TOKEN in the environment or
edit ACCOUNT_TOKEN below, then run:
    python3 ShodanSyncReport.py
"""

import os
import sys
import time
from datetime import datetime
from pathlib import Path

import requests
from openpyxl import Workbook
from openpyxl.styles import Font

# ----------------------------------------------------------------------------
# Settings - edit these
# ----------------------------------------------------------------------------
BASE_URL = os.environ.get("RUNZERO_BASE_URL", "https://console.runzero.com/api/v1.0")
ACCOUNT_TOKEN = os.environ.get("RUNZERO_ACCOUNT_TOKEN", "")
INCLUDE_INACTIVE_ORGS = False
# Leave empty to write to ~/Downloads/shodan_sync_report_<timestamp>.xlsx
OUTPUT_FILE = ""
# ----------------------------------------------------------------------------

REQUEST_TIMEOUT_SECONDS = 60
RETRIES = 3

SHODAN_SOURCE_ID = 15

# Recurring task definitions in these states are no longer scheduled to run.
INACTIVE_TASK_STATUSES = {"canceled", "cancelled"}


def build_session() -> requests.Session:
    session = requests.Session()
    session.headers.update({
        "Authorization": f"Bearer {ACCOUNT_TOKEN}",
        "Accept": "application/json",
    })
    return session


def api_get(session: requests.Session, path: str, params: dict = None) -> list:
    url = f"{BASE_URL}{path}"
    for attempt in range(1, RETRIES + 1):
        try:
            response = session.get(url, params=params, timeout=REQUEST_TIMEOUT_SECONDS)
            break
        except (requests.exceptions.ConnectionError, requests.exceptions.Timeout):
            if attempt == RETRIES:
                raise
            time.sleep(2 * attempt)

    if response.status_code == 401:
        sys.exit("ERROR: Unauthorized - check that the account API token is set and valid.")
    if response.status_code == 403:
        sys.exit(f"ERROR: Forbidden for {path}. The token must be an account-scoped API key.")
    response.raise_for_status()

    data = response.json()
    if isinstance(data, list):
        return [item for item in data if isinstance(item, dict)]
    return [data] if isinstance(data, dict) else []


def fetch_organizations(session: requests.Session) -> list:
    orgs = [
        org for org in api_get(session, "/account/orgs")
        if org.get("id") and (INCLUDE_INACTIVE_ORGS or not org.get("inactive"))
    ]
    orgs.sort(key=lambda org: (org.get("name") or "").lower())
    return orgs


def is_shodan_task(task: dict) -> bool:
    # Integration tasks run from the cloud are stored as type "connector" with the
    # probes param removed, so they can only be identified by source_id.
    if task.get("source_id") == SHODAN_SOURCE_ID:
        return True
    params = task.get("params") or {}
    probes = str(params.get("probes", "")).lower()
    return "shodan" in {probe.strip() for probe in probes.split(",")}


def has_recurring_shodan_sync(session: requests.Session, org: dict) -> bool:
    tasks = api_get(session, "/org/tasks", params={"_oid": org["id"], "search": "recur:t"})
    return any(
        task.get("recur")
        and (task.get("status") or "").lower() not in INACTIVE_TASK_STATUSES
        and is_shodan_task(task)
        for task in tasks
    )


def resolve_output_file() -> Path:
    if OUTPUT_FILE:
        return Path(OUTPUT_FILE).expanduser()
    name = f"shodan_sync_report_{datetime.now().strftime('%Y%m%d_%H%M%S')}.xlsx"
    downloads = Path.home() / "Downloads"
    return (downloads if downloads.is_dir() else Path.cwd()) / name


def write_workbook(path: Path, rows: list) -> None:
    workbook = Workbook()
    sheet = workbook.active
    sheet.title = "Shodan Sync"
    sheet.append(["Organization", "Recurring Shodan Sync"])
    for cell in sheet[1]:
        cell.font = Font(bold=True)
    for row in rows:
        sheet.append(row)
    sheet.column_dimensions["A"].width = max(
        [len("Organization")] + [len(name) for name, _ in rows]
    ) + 2
    sheet.column_dimensions["B"].width = len("Recurring Shodan Sync") + 2
    sheet.freeze_panes = "A2"
    path.parent.mkdir(parents=True, exist_ok=True)
    workbook.save(path)


def main() -> None:
    if not ACCOUNT_TOKEN:
        sys.exit("ERROR: Set RUNZERO_ACCOUNT_TOKEN or ACCOUNT_TOKEN to an account API key.")

    session = build_session()
    orgs = fetch_organizations(session)
    print(f"Checking {len(orgs)} organization(s) for recurring Shodan sync tasks...")

    rows = []
    for org in orgs:
        name = org.get("name") or org["id"]
        try:
            found = has_recurring_shodan_sync(session, org)
            result = "Yes" if found else "No"
        except requests.exceptions.RequestException as err:
            print(f"WARNING: could not read tasks for {name}: {err}")
            result = "Error"
        print(f"  {name}: {result}")
        rows.append((name, result))

    output = resolve_output_file()
    write_workbook(output, rows)
    yes_count = sum(1 for _, result in rows if result == "Yes")
    print(f"\n{yes_count}/{len(rows)} organization(s) have a recurring Shodan sync.")
    print(f"Wrote {output}")


if __name__ == "__main__":
    main()
