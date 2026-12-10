import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/models/intake_case.dart';

void main() {
  test('legacy journal records preserve export fields and ignore old KPIs', () {
    final record = IntakeCase.fromJson({
      'id': 'legacy-1',
      'complaint': 'Не заряжается',
      'st': <String, Object?>{},
      'cost': '1500',
      'hours': '2.5',
      'act': 'АКТ ПРИЁМКИ\nОсмотр выполнен.',
      'openCount': 1,
      'revenueTotal': 1500,
    });

    expect(record.cost, '1500');
    expect(record.hours, '2.5');
    expect(record.actText, 'АКТ ПРИЁМКИ\nОсмотр выполнен.');
    expect(record.toJson()['cost'], '1500');
    expect(record.toJson()['hours'], '2.5');
    expect(record.toJson()['act'], 'АКТ ПРИЁМКИ\nОсмотр выполнен.');
    expect(record.toJson().containsKey('openCount'), isFalse);
    expect(record.toJson().containsKey('revenueTotal'), isFalse);
  });

  test('journal records without optional legacy fields still load', () {
    final record = IntakeCase.fromJson({
      'complaint': 'Не заряжается',
      'st': <String, Object?>{},
    });

    expect(record.cost, isEmpty);
    expect(record.hours, isEmpty);
    expect(record.actText, isEmpty);
  });
}
