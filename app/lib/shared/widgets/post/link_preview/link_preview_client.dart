import 'package:http/http.dart' as http;

/// Browsers can't read another site's page: the web build's CSP
/// (connect-src) and the sites' CORS rules block the request, which only
/// logs a console error. So web shows the link without a fetched title.
http.Client? linkPreviewClient() => null;
