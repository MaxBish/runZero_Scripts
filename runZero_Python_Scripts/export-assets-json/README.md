# Export Assets to JSON

Export every asset matching an editable runZero search query to a JSON file.
The script uses `GET /api/v1.0/export/org/assets.json`, which returns all
matching assets without pagination, and preserves every returned field.

## Setup

Use Python 3.8 or newer in your Python virtual environment. Install the dependency:

```bash
python3 -m pip install requests
```

Set an organization API token with asset export access in `RUNZERO_ORG_TOKEN`.
Keep the token out of the script and source control.

## Settings

Edit the settings near the top of [ExportAssetsJSON.py](./ExportAssetsJSON.py):

```python
BASE_URL = "https://console.runzero.com/api/v1.0"
SEARCH = "os:windows"
OUTPUT_FILE = "~/Downloads/runzero_assets.json"
```

- `BASE_URL`: HTTPS console API URL; change it for a self-hosted console.
- `SEARCH`: the asset search query, for example `type:server and alive:t`.
- `OUTPUT_FILE`: full destination filename, including `.json`. Supports `~`;
  relative paths are resolved from the directory where you run the command.

## Run

From this folder, with `RUNZERO_ORG_TOKEN` set:

```bash
python3 ExportAssetsJSON.py
```

Missing destination directories are created automatically. The output is a
pretty-printed JSON array of complete asset objects; no matches produces `[]`.
An existing file is replaced only after a successful export and complete write.
On macOS/Linux, the exported file is readable and writable only by its owner.
Treat exports as sensitive data and do not commit them to source control.
Errors are printed to stderr and produce a nonzero exit status.

## Tests

Tests use mocked API responses and do not require a token or live console:

```bash
python3 -m unittest discover -s . -p 'test_*.py'
```
