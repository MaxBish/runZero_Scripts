# This is a runZero Custom Integration, please see https://github.com/runZeroInc/runzero-custom-integrations for details.

CONFIG = {
    "id": "runzero-assetnote",
    "name": "AssetNote",
    "type": "inbound",
    "description": "Imports assets and vulnerability findings from AssetNote.",
    "version": "26111702",
    "minVersion": "5.1.0",
    "maxPages": 10000,
    "matchBehavior": "no-mac-break no-ip-break no-name-break",
    "params": [
        {"key": "api_url", "label": "Instance URL (https://<instance>.assetnotecloud.com)", "type": "url", "required": True},
        {"key": "api_token", "label": "API Token", "type": "secret", "required": True},
    ],
    "includes": {"tls_": OPTIONS_TLS, "http_": OPTIONS_HTTP},
}

load("runzero.types", "ImportAsset", "Vulnerability", "to_custom_attributes")
load("coerce", "as_dict", "as_list")
load("net", "network_interface")
load("kwargs", "require", "get_string", "get_http_options")
load("http", "post_json")
load("re", re_match="match")
load("time", "parse_ts")

# AssetNote recommends 25 assets per page as safe/reliable for the
# paginated GraphQL API.
PAGE_SIZE = 25

# AssetNote's API is GraphQL-only; asset listings are paged with
# count/page arguments (page is 0-indexed). There is no documented
# pageInfo on the connection, so paging stops when a page returns
# fewer than PAGE_SIZE edges. Only fields from AssetNote's published
# fragments are queried: an unknown field fails the entire query.
ASSETS_QUERY = """
query {
  assets(s:[{field:"id", dir:ASC}], count:%d, page:%d) {
    edges {
      node {
        __typename
        ... on BaseAsset {
          id
          humanName
          host
          assetType
          isOnline
          sensitiveEntity
          bestGuessUrl
          assetGroupId
          assetGroup { name }
          ... on IpAsset { ipAddress }
          ... on CloudAsset {
            ipAddress
            activeARecords {
              edges { node { ... on ADnsRecord { ipAddress } } }
            }
            activeCnameRecords {
              edges { node { ... on CnameDnsRecord { rawRecord } } }
            }
          }
          ... on SubdomainAsset {
            subdomain
            activeARecords {
              edges { node { ... on ADnsRecord { ipAddress } } }
            }
            activeCnameRecords {
              edges { node { ... on CnameDnsRecord { rawRecord } } }
            }
          }
        }
      }
    }
  }
}
"""

FINDINGS_QUERY = """
query ($count: Int, $page: Int) {
  vulnerabilities(count: $count, page: $page) {
    edges {
      node {
        id
        assetId
        category
        exposureType
        severityString
        severityCustomFloat
        triageState
        isIgnored
        created
        lastDetected
        signature {
          ... on BaseExposureSignature {
            name
            definitionName
            cve
          }
        }
      }
    }
  }
}
"""

def _id(value):
    return str(value) if type(value) in ["string", "int"] else ""

def _finding(item, finding_id):
    signature = as_dict(item.get("signature"))
    name = signature.get("name") or signature.get("definitionName") or "AssetNote finding {}".format(finding_id)
    severity = str(item.get("severityString") or "").strip().lower()
    params = {
        "id": finding_id,
        "name": str(name)[:256],
        "customAttributes": to_custom_attributes(item, exclude=["id", "assetId"]),
    }
    category = item.get("category") or item.get("exposureType")
    if category:
        params["category"] = str(category)[:256]
    rank = {"info": 0, "informational": 0, "low": 1, "medium": 2, "high": 3, "critical": 4}.get(severity)
    if rank != None:
        params["severityRank"] = rank
    cves = signature.get("cve")
    if type(cves) == "string":
        cves = [cves]
    for value in as_list(cves):
        if type(value) != "string":
            continue
        cve = value.strip().upper()
        if re_match(r"^CVE-[0-9]{4}-[0-9]+$", cve):
            params["cve"] = cve
            break
    first = parse_ts(item.get("created"))
    last = parse_ts(item.get("lastDetected"))
    if first:
        params["firstDetectedTS"] = first
    if last:
        params["lastDetectedTS"] = last
    return Vulnerability(**params)

def _findings_by_asset(endpoint, options):
    by_asset = {}
    skipped = 0
    page = 0
    pages = pager("assetnote-findings")
    while pages.next():
        data, err = post_json(endpoint, json={
            "query": FINDINGS_QUERY,
            "variables": {"count": PAGE_SIZE, "page": page},
        }, **options)
        if err:
            print("AssetNote findings request failed on page {}: {}; continuing with inventory only".format(page, err))
            return {}
        data = as_dict(data)
        errors = as_list(data.get("errors"))
        if errors:
            print("AssetNote findings GraphQL error on page {}: {}; continuing with inventory only".format(page, as_dict(errors[0]).get("message", str(errors[0]))))
            return {}
        connection = as_dict(as_dict(data.get("data")).get("vulnerabilities"))
        edges = connection.get("edges")
        if type(edges) != "list":
            print("AssetNote findings response missing edges on page {}; continuing with inventory only".format(page))
            return {}
        for edge in edges:
            item = as_dict(as_dict(edge).get("node"))
            if item.get("isIgnored") == True or str(item.get("triageState") or "").upper() == "RESOLVED":
                continue
            asset_id = _id(item.get("assetId"))
            finding_id = _id(item.get("id"))
            if not asset_id or not finding_id or len(finding_id) > 256:
                skipped += 1
                continue
            by_asset.setdefault(asset_id, {})[finding_id] = _finding(item, finding_id)
        if len(edges) < PAGE_SIZE:
            break
        page += 1
    if skipped:
        print("Skipped {} AssetNote findings without a usable asset ID and finding ID".format(skipped))
    return by_asset

def asset_ips(item):
    ips = []
    ip = item.get("ipAddress")
    if ip:
        ips.append(ip)
    records = item.get("activeARecords") or {}
    for edge in records.get("edges", []) or []:
        rec_ip = (edge.get("node") or {}).get("ipAddress")
        if rec_ip and rec_ip not in ips:
            ips.append(rec_ip)
    return ips

def asset_hostnames(item):
    names = []
    for key in ["host", "subdomain", "humanName"]:
        name = item.get(key)
        if name and name not in names:
            names.append(name)
    # CNAME targets are additional names that resolve to this asset.
    cnames = item.get("activeCnameRecords") or {}
    for edge in cnames.get("edges", []) or []:
        raw = (edge.get("node") or {}).get("rawRecord")
        if raw and raw not in names:
            names.append(raw.rstrip("."))
    return names

def main(*args, **kwargs):
    require(kwargs, "api_url", "api_token")
    base_url = get_string(kwargs, "api_url")
    token = get_string(kwargs, "api_token")

    options = get_http_options(kwargs, "http_", "tls_", {
        "X-ASSETNOTE-MACHINE-TOKEN": token,
        "Content-Type": "application/json",
        "Accept": "application/json",
        # post_json uses a fresh transport per request, so idle connections cannot be reused.
        "Connection": "close",
    })

    endpoint = "{}/api/v2/graphql".format(base_url.rstrip("/"))
    findings_by_asset = _findings_by_asset(endpoint, options)
    total = 0
    page = 0
    pages = pager("assetnote-assets")
    while pages.next():
        query = ASSETS_QUERY % (PAGE_SIZE, page)
        data, err = post_json(endpoint, json={"query": query}, **options)
        if err:
            print("Error fetching AssetNote assets: {}".format(err))
            break
        data = data or {}

        errors = data.get("errors", []) or []
        if errors:
            first = errors[0]
            msg = first.get("message", str(first)) if type(first) == "dict" else str(first)
            print("AssetNote GraphQL error: {}".format(msg))
            break

        assets = (data.get("data") or {}).get("assets") or {}
        edges = assets.get("edges", []) or []
        if not edges:
            break

        batch = []
        for edge in edges:
            item = edge.get("node") or {}
            asset_id = _id(item.get("id"))
            if not asset_id:
                continue

            hostnames = asset_hostnames(item)

            ips = asset_ips(item)
            nic = network_interface(ips=ips)
            nics = [nic] if nic else []

            batch.append(ImportAsset(
                id=asset_id,
                hostnames=hostnames,
                networkInterfaces=nics,
                vulnerabilities=findings_by_asset.pop(asset_id, {}).values(),
                customAttributes=to_custom_attributes(item, exclude=["id", "activeARecords", "activeCnameRecords"]),
            ))

        if batch:
            total += report_assets(batch)

        # The documented pagination contract: a short page means we're done.
        if len(edges) < PAGE_SIZE:
            break
        page += 1

    if findings_by_asset:
        print("Skipped AssetNote findings for {} asset IDs not returned by inventory".format(len(findings_by_asset)))
    print("Imported {} assets from AssetNote".format(total))
    return None
