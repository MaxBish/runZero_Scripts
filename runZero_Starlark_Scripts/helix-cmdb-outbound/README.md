# Custom Integration: BMC Helix CMDB Outbound

This outbound integration exports runZero assets and upserts CI records into
BMC Helix CMDB using the v2 `CONFIG` model.

## Requirements

- Superuser access to Custom Integrations in runZero.
- A runZero export token with access to the org asset export endpoint.
- Helix API credentials with permission to authenticate and create or update CI records.
- A dedicated JWT signing private key and matching public certificate registered with Helix RSSO.
- HTTPS URLs for the runZero console, Helix API, and Helix authentication endpoint.

## Parameters

- `runzero_export_token`: Bearer token used to export runZero assets.
- `helix_client_id`: Helix RSSO OAuth client ID.
- `helix_client_secret`: Helix RSSO OAuth client secret (used for HTTP Basic auth on the token request).
- `helix_jwt_private_key`: unencrypted PEM private key used to sign the JWT assertion. Enter the key contents in the integration's secret field; the script does not read it from the Explorer's filesystem. Provide only the matching public certificate to BMC. Restrict access to the key and rotate it and the registered certificate together.
- `helix_jwt_algorithm`: JWT signing algorithm. Default: `RS256`.
- `helix_jwt_subject`: RSSO login ID sent as the JWT `sub` claim. Default: `runzero-apiaccess`.
- `helix_token_audience`: the RSSO realm's Application Domain, sent as the `audience` form parameter on the token request. Confirm the exact value with Helix Ops.
- `runzero_console_url`: runZero console base URL. Default: `https://console.runzero.com`.
- `runzero_search`: runZero export filter. Default: `alive:t`.
- `helix_api_base`: Helix REST API base URL, for example `https://servicedeskonline-dev-restapi.onbmc.com`.
- `helix_auth_base`: Helix SSO base URL, for example `https://au-rsso1-dev.onbmc.com/rsso`.
- `helix_dataset_id`: Helix dataset ID. Default: `BMC.ASSET.SANDBOX`.
- `auth_login_path`, `cmdb_query_path`, `cmdb_create_path`, `cmdb_update_path`, `ast_attributes_path`: override API paths when needed. The default token path is `/oauth2/v1.1/token` and the default CMDB paths use `/api/cmdb/v1.0/instances`.
- `post_ast_attributes`: optionally create `AST:Attributes` linkage records after upserts.
- `rz_http_*` / `rz_tls_*`: runZero HTTP and TLS options for export calls.
- `helix_http_*` / `helix_tls_*`: Helix HTTP and TLS options for destination API calls.

## Processing model

1. Export assets from runZero with the configured search filter.
2. Build a signed JWT assertion (`sub`/`aud`/`iss`/`iat`/`exp`/`jti`, `aud` = the token endpoint URL) and exchange it at the Helix RSSO token endpoint using the `urn:ietf:params:oauth:grant-type:jwt-bearer` grant, with the client ID/secret sent as HTTP Basic auth and the Application Domain sent as the `audience` form parameter.
3. Route each asset into the relevant Helix classes based on available fields.
4. Build class payloads from the embedded spreadsheet-derived mappings.
5. Look up by CI name and, for computer and hardware classes, fall back to serial number. Child class lookups also include the computer system name.

## Match behavior

- One Helix match: update the existing instance.
- Zero Helix matches: create a new instance.
- Multiple Helix matches: log a conflict and mark the record as failed.
- A failed or unexpected lookup fails the task rather than creating a CI.
- Lookup values containing characters outside letters, numbers, `.`, `_`, `:`, and `-` fail the task.

## Mapping source

- `CLASS_FIELD_MAPPINGS` contains spreadsheet-derived field mappings.
- `LIFECYCLE_TO_BMC_STATUS` contains lifecycle-to-status translations.

## Notes

- This is an outbound integration; it performs remote writes and returns `None`.
- The script currently routes assets into the default five Helix classes embedded in the script.
- Authentication uses BMC's RSSO PREAUTH OAuth JWT Assertion (JWT bearer) grant, not a browser-based Authorization Code flow. BMC must register the certificate corresponding to the configured signing key.
- Test against a sandbox dataset with a small `runzero_search` before enabling scheduled writes. Confirm the create and update request formats, required attributes, and class mappings against the target Helix deployment. The script does not create CMDB relationships and currently exports only the first IP and MAC address for each asset.
- The LAN endpoint name currently uses the host name. BMC's common data model specifies a MAC address and index; confirm the target deployment's naming requirements before writing LAN endpoints.

## References

- https://help.runzero.com/docs/custom-integration-scripts/
- https://help.runzero.com/docs/custom-integration-starlark-libraries/
- https://community.bmc.com/s/article/Authenticate-to-OAuth2-0-for-usage-in-Helix-ITSM-REST-API
