import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';

void main() {
  for (final source in MapTileSource.values) {
    testWidgets('Системная тема обновляет подложку ${source.name} без пересоздания', (t) async {
      final system = t.platformDispatcher;
      system.platformBrightnessTestValue = Brightness.light;
      addTearDown(system.clearPlatformBrightnessTestValue);
      final container = ProviderContainer(overrides: [
        themeControllerProvider.overrideWithValue(ThemePreference.system),
        mapTileSourceProvider.overrideWithValue(source),
      ]);
      addTearDown(container.dispose);
      final subscription = container.listen(resolvedMapTileSourceProvider, (_, _) {});
      final light = subscription.read();
      expect(light.needsDarkFilter, isFalse);
      expect(light.needsLightFilter, source != MapTileSource.esriSatellite);
      system.platformBrightnessTestValue = Brightness.dark;
      await t.pump(Duration.zero);
      final dark = subscription.read();
      expect(dark.needsLightFilter, isFalse);
      if (source == MapTileSource.cartoPositron) {
        expect(light.urlTemplate, contains('World_Light_Gray_Base'));
        expect(dark.urlTemplate, contains('World_Dark_Gray_Base'));
        expect(dark.needsDarkFilter, isFalse);
      } else {
        expect(dark.urlTemplate, light.urlTemplate);
        expect(dark.needsDarkFilter, source != MapTileSource.esriSatellite);
      }
      system.platformBrightnessTestValue = Brightness.light;
      await t.pump(Duration.zero);
      expect(subscription.read().urlTemplate, light.urlTemplate);
      expect(subscription.read().needsDarkFilter, isFalse);
    });
  }

  test('all 5 map tile options resolve to distinct, key-free tile URLs in light & dark mode', () {
    expect(mapTileDisplayOptions.length, equals(5));
    expect(
      mapTileDisplayOptions.map((o) => o.source).toSet(),
      equals(MapTileSource.values.toSet()),
    );

    for (final isDark in [false, true]) {
      final resolvedUrls = <String>{};
      for (final option in mapTileDisplayOptions) {
        final cfg = resolveMapTileConfig(option.source, isDark: isDark);
        expect(cfg.urlTemplate, startsWith('https://'));
        // CARTO и Stadia требуют API-ключ и отдают заглушку / 401 — их быть не должно.
        expect(cfg.urlTemplate, isNot(contains('cartocdn.com')));
        expect(cfg.urlTemplate, isNot(contains('stadiamaps.com')));
        expect(cfg.maxNativeZoom, inInclusiveRange(16, 19));
        if (cfg.urlTemplate.contains('{s}')) {
          expect(cfg.subdomains, isNotEmpty);
        }
        resolvedUrls.add(cfg.urlTemplate);
      }
      // Все 5 кнопок должны соответствовать разным источникам, а не дублировать один URL.
      expect(resolvedUrls.length, equals(5));
    }

    // В тёмной теме Минимализм использует нативную тёмную карту Esri без инверсии.
    final minimalDark = resolveMapTileConfig(MapTileSource.cartoPositron, isDark: true);
    expect(minimalDark.urlTemplate, contains('World_Dark_Gray_Base'));
    expect(minimalDark.needsDarkFilter, isFalse);

    final minimalLight = resolveMapTileConfig(MapTileSource.cartoPositron, isDark: false);
    expect(minimalLight.urlTemplate, contains('World_Light_Gray_Base'));
    expect(minimalLight.needsDarkFilter, isFalse);
  });
}
