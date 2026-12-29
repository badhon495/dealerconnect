/// Boundary between the app and the paint distributor's SAP-style ERP.
///
/// Every method returns raw OData v2 JSON maps (the same shapes a real SAP
/// Gateway service would return) rather than domain models; feature data
/// layers map them into domain objects. `FakeErpApi` implements this
/// in-process for the demo, and the sync engine talks only to this interface.
///
/// Mapping to a real SAP Gateway OData v2 service (`ZDC_SRV`):
/// - **Auth:** Gateway requests carry an `Authorization` header. Production
///   deployments typically use Basic auth over HTTPS, SAML 2.0 assertion
///   bearer tokens (`SAML2` / `Authorization: Bearer ...`), or OAuth 2.0
///   tokens issued by SAP Cloud Platform / BTP. `login` and `refreshToken`
///   model the token flow; an interceptor attaches the bearer token.
/// - **CSRF:** modifying calls (`POST`/`PUT`/`DELETE`) to Gateway require a
///   CSRF token. Fetch it first with a `GET` (e.g. to the service root
///   `/sap/opu/odata/sap/ZDC_SRV/`) sending the header
///   `X-CSRF-Token: Fetch`; then replay the value from the `x-csrf-token`
///   response header on the `POST`, keeping the `SAP_SESSIONID` /
///   `MYSAPSSO2` cookies intact. In Dio this means a shared cookie jar and
///   re-fetching the token on HTTP 403 `CSRF token validation failed`.
/// - **Pagination / filtering:** collections are read with OData system query
///   options `$top` (page size), `$skip` (offset), `$filter` (e.g.
///   `$filter=ORT01 eq 'Uttara'`), and `$orderby`, following the
///   `d.__next` link until absent. Responses use `{"d": {"results": [...]}}`
///   and single entities use `{"d": {...}}`.
/// - **Errors:** Gateway business errors arrive as an OData error envelope
///   `{"error": {"code": "CREDIT_LIMIT", "message": {"value": "..."}}}`,
///   mapped to `ApiException.business`. Transport failures map to
///   `ApiException.network`, and timeouts to `ApiException.timeout`.
/// - **Idempotency:** standard OData has no idempotency key for `POST`, so
///   the client sends its `clientOrderId` UUID v4 in an `X-Idempotency-Key`
///   header. The fake honours it in memory; a real ABAP service would persist
///   the key (e.g. in a custom Z-table) and return
///   the original `VBELN` on replays.
abstract class ErpApi {
  /// Fetches dealer master data.
  ///
  /// Real service: `GET /sap/opu/odata/sap/ZDC_SRV/DealerSet?$top=1000&$skip=0`
  /// (optionally with `$filter` and `$orderby=KUNNR`), paging through
  /// `d.__next`. Returns `{"d": {"results": [...]}}` of Customer records
  /// (`KUNNR`, `NAME1`, `ORT01`, `KLIMK`, `SKFOR`, `ZZLAT`, `ZZLNG`).
  Future<Map<String, Object?>> fetchDealers();

  /// Fetches product master data.
  ///
  /// Real service: `GET /sap/opu/odata/sap/ZDC_SRV/ProductSet?$top=1000&$skip=0`
  /// (optionally `$filter=MATNR eq '...'` or `substringof(...)`), paging
  /// through `d.__next`. Returns `{"d": {"results": [...]}}` of Material
  /// records (`MATNR`, `MAKTX`, `MEINS`, `NETPR`, `LABST`,
  /// `ZZQR`).
  Future<Map<String, Object?>> fetchProducts();

  /// Submits a new sales order.
  ///
  /// Real service: `POST /sap/opu/odata/sap/ZDC_SRV/SalesOrderSet` after
  /// fetching a CSRF token (`GET` with `X-CSRF-Token: Fetch`); header
  /// `X-Idempotency-Key: <idempotencyKey>` carries the device-generated
  /// `clientOrderId`. Body is the SAP-shaped order DTO (header plus
  /// `to_Items` lines). Returns the created entity as `{"d": {...}}` with
  /// `VBELN` (sales document number). A credit-limit failure returns the
  /// OData error envelope, surfaced as `ApiException.business` with code
  /// `CREDIT_LIMIT`. Repeating a submission with the same key returns the
  /// same `VBELN` instead of creating a duplicate order.
  Future<Map<String, Object?>> submitOrder(
    Map<String, Object?> orderDto, {
    required String idempotencyKey,
  });

  /// Submits a dealer check-in visit.
  ///
  /// Real service: `POST /sap/opu/odata/sap/ZDC_SRV/VisitSet` with the CSRF
  /// token and `X-Idempotency-Key: <idempotencyKey>`. Body carries the
  /// dealer number, GPS latitude/longitude, accuracy and device timestamp.
  /// Returns `{"d": {...}}` with the created visit document number.
  Future<Map<String, Object?>> submitVisit(
    Map<String, Object?> visitDto, {
    required String idempotencyKey,
  });

  /// Submits a dealer payment.
  ///
  /// Real service: `POST /sap/opu/odata/sap/ZDC_SRV/PaymentSet` with the CSRF
  /// token and `X-Idempotency-Key: <idempotencyKey>`. Body carries the dealer
  /// number, amount in taka as a SAP decimal string, method and reference.
  /// Returns `{"d": {...}}` with the created payment document number.
  Future<Map<String, Object?>> submitPayment(
    Map<String, Object?> paymentDto, {
    required String idempotencyKey,
  });

  /// Authenticates a sales rep and returns access/refresh tokens.
  ///
  /// Real service: in a token-based setup this is `POST` to the OAuth 2.0
  /// token endpoint (or SAML/IDP login) and the resulting bearer token is
  /// attached to Gateway calls; in a simpler Basic-auth Gateway setup the
  /// credentials are verified with a lightweight `GET` to the service root.
  /// Returns an OData-shaped map (`{"d": {...}}` containing the access token,
  /// refresh token and expiry) so the mock and the app share one contract.
  /// Invalid credentials surface as `ApiException.unauthorized`.
  Future<Map<String, Object?>> login(String username, String password);

  /// Exchanges a refresh token for a new access token.
  ///
  /// Real service: the OAuth 2.0 `grant_type=refresh_token` call used by the
  /// Dio auth interceptor when Gateway answers HTTP 401. Returns
  /// `{"d": {...}}` with the rotated access token (and refresh token).
  /// Expired/invalid refresh tokens surface as `ApiException.unauthorized`.
  Future<Map<String, Object?>> refreshToken(String refreshToken);
}
