import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/features/transfer/logic/self_signed_cert.dart';

void main() {
  test('cert', () {
    final sw = Stopwatch()..start();
    final id = generateSelfSignedIdentitySync(ips: ['127.0.0.1']);
    print('${sw.elapsedMilliseconds} ms ${id.sha256}');
    id.serverContext();
  });
}
