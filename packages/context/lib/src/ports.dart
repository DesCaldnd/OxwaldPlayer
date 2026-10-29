/// Network access port: one HTTP GET returning the response body.
///
/// Implementations must throw on transport errors and on non-2xx statuses; callers in this package catch everything
/// and degrade to "unknown" values. Keeping HTTP behind a port leaves the package pure Dart and testable offline.
abstract interface class HttpGetPort {
  Future<String> get(Uri uri);
}
