#!/usr/bin/env python3
"""Export runZero assets matching an editable search query to a JSON file."""

import json
import os
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlsplit

import requests

# Settings - edit these.
BASE_URL = "https://console.runzero.com/api/v1.0"
SEARCH = "os:windows"
OUTPUT_FILE = "~/Downloads/runzero_assets.json"

REQUEST_TIMEOUT_SECONDS = 900


def fetch_assets(session: requests.Session) -> list:
    response = session.get(
        f"{BASE_URL.rstrip('/')}/export/org/assets.json",
        params={"search": SEARCH},
        timeout=REQUEST_TIMEOUT_SECONDS,
        allow_redirects=False,
    )
    with response:
        if response.status_code == 401:
            raise ValueError("Unauthorized - check RUNZERO_ORG_TOKEN.")
        if response.status_code == 403:
            raise ValueError("Forbidden - check the token's asset export permissions.")
        if response.status_code != 200:
            raise ValueError(f"Asset export failed with HTTP {response.status_code}.")
        try:
            assets = response.json()
        except requests.exceptions.JSONDecodeError as exc:
            raise ValueError("Asset export returned invalid JSON.") from exc
        if not isinstance(assets, list) or any(
            not isinstance(asset, dict) for asset in assets
        ):
            raise ValueError("Asset export must return a JSON array of asset objects.")
        return assets


def save_assets(assets: list, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=destination.parent,
            prefix=f".{destination.name}.",
            suffix=".tmp",
            delete=False,
        ) as handle:
            temporary_path = Path(handle.name)
            json.dump(assets, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
        # Replace the destination only after the complete export is written.
        temporary_path.replace(destination)
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)


def main() -> int:
    token = os.environ.get("RUNZERO_ORG_TOKEN", "").strip()
    if not token:
        print("ERROR: Missing RUNZERO_ORG_TOKEN environment variable.", file=sys.stderr)
        return 1

    try:
        base_url = urlsplit(BASE_URL)
    except ValueError:
        print("ERROR: BASE_URL is not a valid API URL.", file=sys.stderr)
        return 1
    if (
        base_url.scheme != "https"
        or not base_url.hostname
        or base_url.username is not None
        or base_url.password is not None
        or base_url.query
        or base_url.fragment
    ):
        print("ERROR: BASE_URL must be an HTTPS API URL without credentials, query, or fragment.",
              file=sys.stderr)
        return 1
    if not SEARCH.strip() or not OUTPUT_FILE.strip():
        print("ERROR: SEARCH and OUTPUT_FILE must not be empty.", file=sys.stderr)
        return 1

    try:
        destination = Path(OUTPUT_FILE).expanduser()
        with requests.Session() as session:
            session.headers.update({
                "Authorization": f"Bearer {token}",
                "Accept": "application/json",
            })
            assets = fetch_assets(session)
        save_assets(assets, destination)
    except requests.exceptions.RequestException:
        print("ERROR: Asset export request failed; check connectivity and BASE_URL.",
              file=sys.stderr)
        return 1
    except (OSError, ValueError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    print(f"Exported {len(assets)} assets to {destination.resolve()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
