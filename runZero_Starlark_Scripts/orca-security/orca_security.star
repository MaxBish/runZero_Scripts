CONFIG = {
    "id": "runzero-orca-security",
    "name": "Orca Security",
    "type": "inbound",
    "description": "Imports inventory assets from the Orca Security Serving Layer API.",
    "version": "26101402",
    "minVersion": "5.1.260818.0",
    "maxPages": 1000000,
    "params": [
        {
            "key": "api_token",
            "label": "Orca API token",
            "type": "secret",
            "required": True,
        },
        {
            "key": "base_url",
            "label": "Orca API base URL",
            "type": "url",
            "required": True,
            "default": "https://api.orcasecurity.io/api",
        },
        {
            "key": "page_size",
            "label": "Page size",
            "type": "int",
            "required": False,
            "default": 100,
            "min": 1,
            "max": 1000,
        },
        {
            "key": "max_pages",
            "label": "Maximum pages",
            "type": "int",
            "required": False,
            "default": 0,
            "min": 0,
            "max": 1000000,
        },
        {
            "key": "max_assets",
            "label": "Maximum assets",
            "type": "int",
            "required": False,
            "default": 0,
            "min": 0,
            "max": 1000000,
        },
        {
            "key": "max_query_tier",
            "label": "Maximum query tier",
            "type": "int",
            "required": False,
            "default": 2,
            "min": 0,
            "max": 10,
        },
        {
            "key": "enable_full_graph_fetch",
            "label": "Enable full graph fetch",
            "type": "bool",
            "required": False,
            "default": True,
        },
        {
            "key": "debug_raw_api_output",
            "label": "Debug raw API output",
            "type": "bool",
            "required": False,
            "default": False,
        },
        {
            "key": "debug_raw_api_pages",
            "label": "Raw API debug pages",
            "type": "int",
            "required": False,
            "default": 1,
            "min": 0,
            "max": 100,
        },
        {
            "key": "debug_raw_api_max_chars",
            "label": "Raw API debug max chars",
            "type": "int",
            "required": False,
            "default": 4000,
            "min": 0,
            "max": 20000,
        },
        {
            "key": "debug_unmapped_complex_fields",
            "label": "Debug unmapped complex fields",
            "type": "bool",
            "required": False,
            "default": False,
        },
        {
            "key": "debug_unmapped_complex_pages",
            "label": "Unmapped complex debug pages",
            "type": "int",
            "required": False,
            "default": 1,
            "min": 0,
            "max": 100,
        },
        {
            "key": "debug_unmapped_complex_per_type",
            "label": "Unmapped complex samples per type",
            "type": "int",
            "required": False,
            "default": 2,
            "min": 0,
            "max": 100,
        },
        {
            "key": "debug_unmapped_complex_max_chars",
            "label": "Unmapped complex debug max chars",
            "type": "int",
            "required": False,
            "default": 2000,
            "min": 0,
            "max": 20000,
        },
    ],
    "includes": {
        "tls_": OPTIONS_TLS,
        "http_": OPTIONS_HTTP,
    },
}

load('runzero.types', 'ImportAsset')
load('json', json_encode='encode', json_decode='decode')
load('http', http_post='post')
load('kwargs', 'get_bool', 'get_http_options', 'get_int', 'get_string', 'require')
load('net', 'network_interface')

QUERY_ENDPOINT = '/serving-layer/query'
DEFAULT_MODELS = ['Inventory']
TARGET_ASSET_TYPES = [
    'AwsEc2Instance',
    'AwsS3Bucket',
    'AwsWorkSpace',
    'AwsApiGatewayEndpoint',
    'AwsEksCluster',
    'AwsRdsDbCluster',
]
DEFAULT_ORDER_BY = ['-OrcaScore']
## DEFAULT_BUSINESS_UNITS = [
## ]
DEFAULT_SELECT_FIELDS = [
    'Name',
    'group_unique_id',
    'DetectedCrownJewelReason',
    'UserDefinedCrownJewelReason',
    'CiSource',
    'CloudAccount.Name',
    'CloudAccount.CloudProvider',
    'CloudAccount.AutoRemediationEnabled',
    'CloudAccount.CloudAccountType',
    'CloudAccount.CloudProviderId',
    'CloudAccount.HierarchyPath',
    'CloudAccount.OrcaTags',
    'CloudAccount.Tags',
    'CloudAccount.VendorId',
    'OrcaScore',
    'RiskLevel',
    'UiUniqueField',
    'IsAutopilot',
    'Exposure',
    'SensitiveData.Name',
    'SensitiveData.SensitiveData',
    'BusinessUnits.Name',
    'Type',
    'Tags',
    'NewCategory',
    'NewSubCategory',
    'AssetUniqueId',
    'ConsoleUrlLink',
    'AccessEndpoints',
    'BlastRadius',
    'CreationTime',
    'DetectedCrownJewelScore',
    'FirstSeen',
    'GroupUniqueId',
    'ImageDigest',
    'ImageId',
    'ImageName',
    'ImageVersion',
    'IsCrownJewel',
    'IsInternetFacing',
    'LastSeen',
    'ModelTags',
    'Observations',
    'OrcaTags',
    'Region',
    'RelatedCompliances',
    'State',
    'Status',
    'UpdatedTime',
    'Zones',
    'Compute.Name',
    'Compute.group_unique_id',
    'Compute.DetectedCrownJewelReason',
    'Compute.UserDefinedCrownJewelReason',
    'Container.Name',
    'Container.group_unique_id',
    'Container.DetectedCrownJewelReason',
    'Container.UserDefinedCrownJewelReason',
    'Content.Name',
    'Content.group_unique_id',
    'Content.DetectedCrownJewelReason',
    'Content.UserDefinedCrownJewelReason',
    'CustomTags.Tags',
    'Vm.Name',
    'Vm.group_unique_id',
    'Vm.DetectedCrownJewelReason',
    'Vm.UserDefinedCrownJewelReason',
]

def append_unique(values, value):
    if value == None or value == '':
        return
    if value not in values:
        values.append(value)

def append_unique_hostname(values, value):
    if type(value) != 'string':
        return
    candidate = value.strip()
    if candidate == '' or candidate.startswith('arn:'):
        return
    if candidate not in values:
        values.append(candidate)

def is_scalar_value(value):
    return type(value) in ['string', 'int', 'float', 'bool']

def has_non_scalar_entries(values):
    for entry in values:
        if not is_scalar_value(entry):
            return True
    return False

def get_unmapped_complex_data_fields(item):
    result = {}
    if type(item) != 'dict':
        return result

    data = item.get('data')
    if type(data) != 'dict':
        return result

    for key, field in data.items():
        if type(field) != 'dict':
            continue
        value = field.get('value')
        if value == None:
            continue
        if type(value) == 'dict':
            result[key] = value
        elif type(value) == 'list' and has_non_scalar_entries(value):
            result[key] = value

    return result

def print_unmapped_complex_fields_sample(item, page, seen_by_type, max_per_type, max_chars):
    if type(item) != 'dict':
        return

    asset_type = item.get('type')
    if type(asset_type) != 'string' or asset_type == '':
        asset_type = 'unknown'

    seen = seen_by_type.get(asset_type, 0)
    if seen >= max_per_type:
        return

    complex_fields = get_unmapped_complex_data_fields(item)
    if len(complex_fields) == 0:
        return

    seen_by_type[asset_type] = seen + 1
    print(
        'main: unmapped complex sample',
        'page', page,
        'type', asset_type,
        'sample', seen_by_type[asset_type],
        'asset_id', item.get('asset_unique_id') or item.get('id'),
        'fields', list(complex_fields.keys()),
    )
    print(
        'main: unmapped complex payload',
        'page', page,
        'type', asset_type,
        'snippet', str(complex_fields)[:max_chars],
    )

def get_data_value(item, key):
    if type(item) != 'dict':
        return None
    data = item.get('data')
    if type(data) != 'dict':
        return None
    field = data.get(key)
    if type(field) != 'dict':
        return None
    value = field.get('value')
    if value == None or value == '':
        return None
    return value

def get_tags_value(item, tag_key):
    tags = get_data_value(item, 'Tags')
    if type(tags) != 'dict':
        return None
    value = tags.get(tag_key)
    if value == None or value == '':
        return None
    return value

def get_cloud_account_value(item, key):
    if type(item) != 'dict':
        return None
    data = item.get('data')
    if type(data) != 'dict':
        return None
    cloud_account = data.get('CloudAccount')
    if type(cloud_account) != 'dict':
        return None
    account_data = cloud_account.get('data')
    if type(account_data) != 'dict':
        return None
    field = account_data.get(key)
    if type(field) != 'dict':
        return None
    value = field.get('value')
    if value == None or value == '':
        return None
    return value

def cloud_account_obj(item):
    if type(item) != 'dict':
        return None
    data = item.get('data')
    if type(data) != 'dict':
        return None
    value = data.get('CloudAccount')
    if type(value) != 'dict':
        return None
    return value

def build_network_interfaces(item):
    ips = []
    for key in ['PublicIps', 'PrivateIps', 'IpAddresses']:
        value = get_data_value(item, key)
        if type(value) == 'list':
            for entry in value:
                append_unique(ips, entry)
        elif type(value) == 'string':
            append_unique(ips, value)

    if len(ips) == 0:
        return []

    nic = network_interface(ips=ips)
    if nic == None:
        return []
    return [nic]

def build_custom_attributes(item):
    attrs = {}

    for key in ['id', 'name', 'type', 'asset_unique_id', 'group_unique_id', 'cluster_unique_id']:
        value = item.get(key)
        if value != None and value != '' and len(attrs) < 1024:
            attrs[key] = str(value)

    for key in [
        'OrcaScore', 'RiskLevel', 'Exposure', 'Region',
        'NewCategory', 'NewSubCategory', 'Type',
        'State', 'Status', 'IsInternetFacing', 'IsCrownJewel',
        'FirstSeen', 'LastSeen', 'CreationTime', 'UpdatedTime',
        'ConsoleUrlLink', 'BlastRadius',
        'ImageId', 'ImageName', 'ImageVersion',
    ]:
        value = get_data_value(item, key)
        if value != None and len(attrs) < 1024:
            attrs['orca_' + key] = str(value)

    data = item.get('data')
    if type(data) == 'dict':
        for key, field in data.items():
            if len(attrs) >= 1024:
                break
            if type(field) != 'dict':
                continue
            value = field.get('value')
            if value == None:
                continue

            attr_key = 'orca_' + str(key)
            if attrs.get(attr_key) != None:
                continue

            if is_scalar_value(value):
                if str(value) != '':
                    attrs[attr_key] = str(value)
            elif type(value) == 'list':
                scalar_parts = []
                for entry in value:
                    if is_scalar_value(entry) and str(entry) != '':
                        scalar_parts.append(str(entry))
                if len(scalar_parts) > 0:
                    attrs[attr_key] = ','.join(scalar_parts)[:1024]

    cloud_account = cloud_account_obj(item)
    if type(cloud_account) == 'dict':
        for source_key, target_key in [
            ('name', 'orca_cloud_account_name'),
            ('id', 'orca_cloud_account_object_id'),
            ('cluster_unique_id', 'orca_cloud_account_cluster_unique_id'),
            ('last_seen', 'orca_cloud_account_last_seen'),
        ]:
            value = cloud_account.get(source_key)
            if value != None and value != '' and len(attrs) < 1024:
                attrs[target_key] = str(value)

    for source_key, target_key in [
        ('CloudProvider', 'orca_cloud_provider'),
        ('CloudProviderId', 'orca_cloud_account_id'),
    ]:
        value = get_cloud_account_value(item, source_key)
        if value != None and len(attrs) < 1024:
            attrs[target_key] = str(value)

    tags = get_data_value(item, 'Tags')
    if type(tags) == 'dict':
        for tag_key, tag_value in tags.items():
            if tag_value != None and tag_value != '' and len(attrs) < 1024:
                attrs['orca_tag_' + str(tag_key)] = str(tag_value)

    return attrs

def asset_scope(item):
    for value in [
        get_cloud_account_value(item, 'CloudProviderId'),
        get_cloud_account_value(item, 'CloudProvider'),
    ]:
        if type(value) == 'string' and value.strip() != '':
            return value.strip().lower()

    cloud_account = cloud_account_obj(item)
    if type(cloud_account) == 'dict':
        for key in ['id', 'name', 'cluster_unique_id']:
            value = cloud_account.get(key)
            if type(value) == 'string' and value.strip() != '':
                return value.strip().lower()

    return 'global'

def is_target_asset_type(item):
    if type(item) != 'dict':
        return False
    for value in [item.get('type'), get_data_value(item, 'Type')]:
        if type(value) != 'string':
            continue
        normalized = value.strip().lower().replace(' ', '')
        for target in TARGET_ASSET_TYPES:
            if normalized == target.lower().replace(' ', ''):
                return True
    return False

def map_item_to_asset(item):
    if type(item) != 'dict':
        return None

    source_id = item.get('asset_unique_id')
    if source_id == None or source_id == '':
        source_id = get_data_value(item, 'AssetUniqueId')
    if source_id == None or source_id == '':
        print('map_item_to_asset: skipping record with no asset_unique_id')
        return None

    hostnames = []
    for value in [
        get_tags_value(item, 'HostName'),
        get_tags_value(item, 'Name'),
        get_data_value(item, 'Name'),
        item.get('name'),
    ]:
        append_unique_hostname(hostnames, value)

    tags = []
    append_unique(tags, 'source:orca')

    asset_type = item.get('type')
    if type(asset_type) == 'string' and asset_type != '':
        append_unique(tags, 'orca_type:' + asset_type)

    category = get_data_value(item, 'NewCategory')
    if type(category) == 'string' and category != '':
        append_unique(tags, 'orca_category:' + category)

    subcategory = get_data_value(item, 'NewSubCategory')
    if type(subcategory) == 'string' and subcategory != '':
        append_unique(tags, 'orca_subcategory:' + subcategory)

    cloud_provider = get_cloud_account_value(item, 'CloudProvider')
    if type(cloud_provider) == 'string' and cloud_provider != '':
        append_unique(tags, 'orca_cloud_provider:' + cloud_provider)

    os_name = get_data_value(item, 'DistributionName')
    if type(os_name) != 'string':
        os_name = None

    os_version = get_data_value(item, 'DistributionVersion')
    if type(os_version) != 'string':
        os_version = None

    return ImportAsset(
        id='orca:{}:{}'.format(asset_scope(item), str(source_id)),
        hostnames=hostnames,
        tags=tags,
        os=os_name,
        osVersion=os_version,
        networkInterfaces=build_network_interfaces(item),
        customAttributes=build_custom_attributes(item),
    )

def print_sample_item_mapping(item, page):
    if type(item) != 'dict':
        return

    print('main: sample item page', page, 'top-level keys:', list(item.keys()))

    data = item.get('data')
    if type(data) != 'dict':
        print('main: sample item page', page, 'has no dict data field')
        return

    print('main: sample item page', page, 'data keys:', list(data.keys()))
    for key in [
        'Name', 'AssetUniqueId', 'PublicIps', 'PrivateIps',
        'DistributionName', 'DistributionVersion', 'CloudAccount', 'Tags',
    ]:
        if data.get(key) != None:
            print('main: sample item page', page, 'data[' + key + ']:', data.get(key))

def main(*args, **kwargs):
    require(kwargs, 'api_token', 'base_url')

    api_token = get_string(kwargs, 'api_token')
    base_url = get_string(kwargs, 'base_url').rstrip('/')
    page_size = get_int(kwargs, 'page_size', default=100)
    page_limit = get_int(kwargs, 'max_pages', default=0)
    max_assets = get_int(kwargs, 'max_assets', default=0)
    max_query_tier = get_int(kwargs, 'max_query_tier', default=2)
    enable_full_graph_fetch = get_bool(kwargs, 'enable_full_graph_fetch', default=True)
    debug_raw_api_output = get_bool(kwargs, 'debug_raw_api_output', default=False)
    debug_raw_api_pages = get_int(kwargs, 'debug_raw_api_pages', default=1)
    debug_raw_api_max_chars = get_int(kwargs, 'debug_raw_api_max_chars', default=4000)
    debug_unmapped_complex_fields = get_bool(kwargs, 'debug_unmapped_complex_fields', default=False)
    debug_unmapped_complex_pages = get_int(kwargs, 'debug_unmapped_complex_pages', default=1)
    debug_unmapped_complex_per_type = get_int(kwargs, 'debug_unmapped_complex_per_type', default=2)
    debug_unmapped_complex_max_chars = get_int(kwargs, 'debug_unmapped_complex_max_chars', default=2000)

    headers = {
        'Authorization': 'TOKEN ' + api_token,
        'Accept': 'application/json, text/plain, */*',
        'Accept-Language': 'en-US,en;q=0.9',
        'Content-Type': 'application/json',
    }
    http_options = get_http_options(kwargs, 'http_', 'tls_', headers)

    payload_base = {
        'query': {
            'models': DEFAULT_MODELS,
            'type': 'object_set',
            'with': {
                'operator': 'and',
                'type': 'operation',
                'values': [
                    {
                        'keys': ['BusinessUnits'],
                        'models': ['BusinessUnit'],
                        'type': 'object_set',
                        'operator': 'has',
                        'with': {
                            'key': 'Name',
                            'values': DEFAULT_BUSINESS_UNITS,
                            'type': 'str',
                            'operator': 'in',
                        },
                    },
                    {
                        'key': 'Type',
                        'values': TARGET_ASSET_TYPES,
                        'type': 'str',
                        'operator': 'in',
                    },
                ],
            },
        },
        'limit': page_size,
        'max_tier': max_query_tier,
        'get_results_and_count': False,
        'full_graph_fetch': {'enabled': enable_full_graph_fetch},
        'select': DEFAULT_SELECT_FIELDS,
        'order_by[]': DEFAULT_ORDER_BY,
        'debug_enable_bu_tags': True,
    }

    seen_ids = {}
    seen_complex_by_type = {}
    start_at_index = 0
    total_reported = 0

    pages = pager(label='Orca inventory', limit=page_limit)
    while pages.next():
        page = pages.page - 1
        payload = dict(payload_base)
        payload['start_at_index'] = start_at_index

        response = http_post(
            base_url + QUERY_ENDPOINT,
            body=bytes(json_encode(payload)),
            **http_options
        )
        if not response:
            print('main: query failed with no response at page', page)
            break
        if response.status_code != 200:
            print('main: query failed status', response.status_code, 'body', str(response.body)[:500])
            break

        if debug_raw_api_output and page < debug_raw_api_pages:
            print('main: raw api response page', page, 'snippet:', str(response.body)[:debug_raw_api_max_chars])

        payload_data = json_decode(response.body)
        page_items = payload_data.get('data') if type(payload_data) == 'dict' else []
        if type(page_items) != 'list':
            print('main: unexpected response shape', type(payload_data))
            break
        if len(page_items) == 0:
            break

        if debug_raw_api_output and page < debug_raw_api_pages:
            print_sample_item_mapping(page_items[0], page)

        for item in page_items:
            if not is_target_asset_type(item):
                continue
            if debug_unmapped_complex_fields and page < debug_unmapped_complex_pages:
                print_unmapped_complex_fields_sample(
                    item,
                    page,
                    seen_complex_by_type,
                    debug_unmapped_complex_per_type,
                    debug_unmapped_complex_max_chars,
                )

            asset = map_item_to_asset(item)
            if asset == None or seen_ids.get(asset.id) == True:
                continue

            seen_ids[asset.id] = True
            total_reported += report_asset(asset)

            if max_assets > 0 and total_reported >= max_assets:
                print('main: max asset limit reached, stopping at', total_reported)
                return None

        if len(page_items) < page_size:
            break
        start_at_index = start_at_index + len(page_items)

    print('main: finished, reported', total_reported, 'total assets')
    return None
