import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/utils/phone_validator.dart';

void main() {
  test('normalises South African and international numbers like the server', () {
    expect(normalisePhone('082 123 4567'), '+27821234567');
    expect(normalisePhone('27821234567'), '+27821234567');
    expect(normalisePhone('+27 (82) 123-4567'), '+27821234567');
    expect(normalisePhone('+44 7911 123456'), '+447911123456');
    expect(normalisePhone('082123'), isNull);
    expect(normalisePhone('7911123456'), isNull);
    expect(normalisePhone('abc'), isNull);
  });

  test('optional validator accepts blank and rejects junk', () {
    expect(validateOptionalPhone(null), isNull);
    expect(validateOptionalPhone('  '), isNull);
    expect(validateOptionalPhone('0821234567'), isNull);
    expect(validateOptionalPhone('12'), isNotNull);
  });
}
