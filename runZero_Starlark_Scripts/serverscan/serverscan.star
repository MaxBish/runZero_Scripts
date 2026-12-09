# This is a runZero Custom Integration, please see https://github.com/runZeroInc/runzero-custom-integrations for details.

CONFIG = {
    "id": "runzero-serverscan",
    "name": "ServerScan Inventory",
    "type": "inbound",
    "description": "Imports individual hosts from ServerScan targets.",
    "version": "26090102",
    "minVersion": "5.1.260818.0",
    # Targets do not have a stable per-host identifier.
    "matchBehavior": "no-id-match no-id-break",
    "params": [
        {"key": "api_url", "label": "ServerScan URL", "type": "url", "required": True, "default": "https://www.serverscan.com"},
        {"key": "api_token", "label": "Scan Manager User Token", "type": "secret", "required": True, "description": "Use the User Token, not the API Key."},
        {"key": "page_size", "label": "Page size", "type": "int", "default": 100, "min": 1, "max": 100},
    ],
    "includes": {"tls_": OPTIONS_TLS, "http_": OPTIONS_HTTP},
}

load("kwargs", "require", "get_string", "get_int", "get_http_options")
load("http", "get_json")
load("net", "clean_hostname", "ip_address", "network_interface")
load("re", re_match="match")
load("runzero.types", "ImportAsset", "to_custom_attributes")
load("runzero.progress", progress_info="info")
load("time", "sleep")


def collect_target(target, hosts_by_id):
    if type(target) != "dict" or type(target.get("hosts")) != "string":
        fail("serverscan: target must contain a hosts string")
    if target.get("exclude_hosts"):
        fail("serverscan: target has exclusions that cannot be mapped to individual assets")
    if not target["hosts"].strip():
        fail("serverscan: target has no hosts")

    attributes = to_custom_attributes(
        target,
        exclude=["hosts", "credentials"],
        prefix="serverscan",
        separator="_",
    )
    hosts = target["hosts"].replace("\n", ",").replace("\r", ",").replace("\t", ",").replace(" ", ",").split(",")
    for raw in hosts:
        host = raw.strip()
        if not host:
            continue
        if "/" in host or "*" in host or re_match(r"^[0-9.]+-[0-9.]+$", host):
            fail("serverscan: host ranges are not supported: {}".format(host))
        ip = ip_address(host)
        if ip != None:
            host = str(ip)
        else:
            name = clean_hostname(host)
            if not name or not re_match(r"^[a-zA-Z0-9_]([a-zA-Z0-9_.-]*[a-zA-Z0-9_])?$", name):
                fail("serverscan: invalid hostname or host expression: {}".format(host))
            host = name.lower()
        if host not in hosts_by_id:
            hosts_by_id[host] = {"is_ip": ip != None, "attributes": {}}
        merged = hosts_by_id[host]["attributes"]
        for key, value in attributes.items():
            values = merged.setdefault(key, [])
            if value not in values:
                values.append(value)


def main(*args, **kwargs):
    require(kwargs, "api_url", "api_token")
    base_url = get_string(kwargs, "api_url").rstrip("/")
    token = get_string(kwargs, "api_token")
    page_size = get_int(kwargs, "page_size", default=100)
    if page_size < 1 or page_size > 100:
        fail("serverscan: page size must be between 1 and 100")

    http_options = get_http_options(kwargs, "http_", "tls_", {"Authorization": "Bearer " + token})
    targets_url = base_url + "/api/v1/targets"
    hosts_by_id = {}
    seen_cursors = {}
    cursor = None
    for page in range(10000):
        params = {"limit": str(page_size)}
        if cursor != None:
            params["cursor"] = cursor
            sleep("1300ms")
        response, err = get_json(targets_url, params=params, retries=0, **http_options)
        if err:
            fail("serverscan: failed to fetch targets: {}".format(err))
        if type(response) != "dict" or type(response.get("data")) != "list" or "next_cursor" not in response:
            fail("serverscan: invalid target list response")
        for target in response["data"]:
            collect_target(target, hosts_by_id)

        cursor = response["next_cursor"]
        if cursor == None:
            break
        if type(cursor) != "string" or not cursor or cursor in seen_cursors:
            fail("serverscan: invalid or repeated pagination cursor")
        seen_cursors[cursor] = True
    if cursor != None:
        fail("serverscan: target pagination exceeded 10000 pages")

    total = 0
    assets = []
    for host, data in hosts_by_id.items():
        attributes = {}
        for key, values in data["attributes"].items():
            value = " | ".join(values)
            if len(value) > 1023:
                fail("serverscan: combined target attribute exceeds the size limit: {}".format(key))
            attributes[key] = value
        nic = network_interface(ips=[host]) if data["is_ip"] else None
        assets.append(ImportAsset(
            id="serverscan:" + host,
            hostnames=[] if data["is_ip"] else [host],
            networkInterfaces=[nic] if nic else [],
            customAttributes=attributes,
        ))
        if len(assets) == 100:
            total += report_assets(assets)
            assets = []
    if assets:
        total += report_assets(assets)
    progress_info("Imported {} assets from ServerScan".format(total))
    return None
