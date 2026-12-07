import 'package:flutter_test/flutter_test.dart';
import 'package:nova_assistant/build_distribution.dart';

void main() {
  test('isFossDistribution is false when no flavor is set', () {
    expect(isFossDistribution, isFalse);
  });

  test('fossTaskModelBlockedMessage allows litertlm', () {
    expect(fossTaskModelBlockedMessage('.litertlm'), isNull);
  });
}
