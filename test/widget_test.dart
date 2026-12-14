import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/services/settings_service.dart';

void main() {
  test('ResQFlood default language is English', () {
    expect(SettingsService.instance.locale.value.languageCode, 'en');
  });
}
