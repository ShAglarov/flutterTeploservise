import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';

void installIncidentWhatsappTestBinding() {
  if (kIsWeb) _IncidentWhatsappWebBinding();
}

// В Chrome ответ Dio от FakeAdapter проходит через очередь браузера.
// Пока pumpAndSettle выполняет только задачи тестовых часов, индикатор
// загрузки может вращаться бесконечно, а статус доставки не успевает появиться.
class _IncidentWhatsappWebBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  Future<void> pump([
    Duration? duration,
    EnginePhase phase = EnginePhase.sendSemanticsUpdate,
  ]) async {
    await super.pump(duration, phase);
    if (duration == null) return;
    // Не продвигаем часы опроса доставок и не меняем таймаут pumpAndSettle.
    for (var turn = 0; turn < 3; turn++) {
      await runAsync(() => Future<void>.delayed(Duration.zero));
      await super.pump(Duration.zero, phase);
    }
  }
}
