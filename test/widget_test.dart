import 'package:flutter_test/flutter_test.dart';
import 'package:runo_driving/core/protocol/date_archive.dart';

void main() {
  test('smoke formatArchiveDay', () {
    expect(formatArchiveDay(DateTime(2026, 3, 10)), '2026-03-10');
  });
}
