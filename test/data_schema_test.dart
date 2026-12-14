import 'package:flutter_test/flutter_test.dart';
import 'package:phone_intake_flutter/core/data_schema.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Data written by newer builds must migrate forward; older builds ignore the
/// unknown schema key, so nothing breaks in either direction.
void main() {
  test('pre-schema data reads as version 1 and migrates to current', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    expect(DataSchema.read(preferences), 1);
    await DataSchema.migrate(preferences);
    expect(DataSchema.read(preferences), DataSchema.current);
  });

  test('already-current data stays current', () async {
    SharedPreferences.setMockInitialValues({'data.schema_version': 2});
    final preferences = await SharedPreferences.getInstance();
    await DataSchema.migrate(preferences);
    expect(DataSchema.read(preferences), DataSchema.current);
  });

  test('future data keeps its higher version on read', () async {
    SharedPreferences.setMockInitialValues({'data.schema_version': 3});
    final preferences = await SharedPreferences.getInstance();
    expect(DataSchema.read(preferences), 3);
  });
}
