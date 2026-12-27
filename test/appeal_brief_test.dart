import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/widgets/incident_card.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_description_card.dart';

const topic = 'Уборка и благоустройство';
const summary = 'Просит убрать снег во дворе.';
const manual = 'Мастер назначен';
const original =
    'Добрый день! Снег во дворе не убирали уже неделю. Прошу убрать снег.';
const json = {
  'id': 42,
  'gis_appeal_guid': 'qa-42',
  'gis_text': original,
  'gis_topic': topic,
  'gis_summary': summary,
  'gis_brief_source': 'pulse',
  'description': summary,
  'status': 'resolved',
  'created_at': '2026-12-24T11:00:00Z',
};

void main() {
  test(
    'Кэш 39 сохраняет оригинал и ручной черновик, затем принимает суть с сервера',
    () async {
      final db = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (sqlite) {
            sqlite.execute('''
        PRAGMA user_version=39;
        CREATE TABLE incidents (backend_id INTEGER PRIMARY KEY, gis_appeal_guid TEXT, gis_text TEXT, gis_answer_text TEXT, status TEXT);
        INSERT INTO incidents VALUES (37,'old','Исходный текст','Черновик ответа','open');
      ''');
          },
        ),
      );
      addTearDown(db.close);
      final repo = SyncRepository(db);
      final old = (await repo.watchIncidentById(37).first)!;
      expect(old.gisAnswerText, 'Черновик ответа');
      expect(old.gisText, 'Исходный текст');
      expect(old.gisSummary, isNull);
      await repo.upsertIncidents([IncidentResponse.fromJson(json)]);
      for (final item in [
        (await repo.watchIncidentById(42).first)!,
        (await repo.watchAllIncidents().first).singleWhere((i) => i.id == 42),
      ]) {
        expect(item.gisSummary, summary);
        expect(item.gisTopic, topic);
        expect(item.gisText, original);
        expect(item.toJson()['gis_brief_source'], 'pulse');
        expect(item.isDoneInJournal, isTrue);
      }
    },
  );

  test(
    'Ручная суть обновляет журнал и детали без перезаписи ответа и новой заметки',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = SyncRepository(db);
      final before = IncidentResponse.fromJson({
        ...json,
        'description': manual,
        'gis_brief_source': 'local',
        'gis_answer_text': 'Заявка на контроле',
        'updated_at': '2026-12-24T11:00:00.001Z',
      });
      await repo.upsertIncidents([before]);
      final previous = repo.snapshotVersion('incident');
      const result = (
        topic: 'Обслуживание дома',
        summary: 'Во дворе скопился снег. Житель просит организовать уборку.',
        description: manual,
        updatedAt: '2026-12-24T11:02:00.123456Z',
      );
      expect(await repo.applyAppealBrief(before, result), isTrue);
      expect(repo.snapshotVersion('incident'), greaterThan(previous));
      for (final item in [
        (await repo.watchIncidentById(42).first)!,
        (await repo.watchAllIncidents().first).single,
      ]) {
        expect(item.gisSummary, result.summary);
        expect(item.gisBriefSource, 'pulse');
        expect(item.gisTopic, result.topic);
        expect(item.gisText, original);
        expect(item.description, manual);
        expect(item.gisAnswerText, 'Заявка на контроле');
        expect(item.updatedAt, result.updatedAt);
      }
      await repo.upsertIncidents([
        IncidentResponse.fromJson({
          ...json,
          'description': 'Уборка завершена',
          'updated_at': '2026-12-24T11:02:00.123457Z',
        }),
      ]);
      expect(await repo.applyAppealBrief(before, result), isFalse);
      final after = (await repo.watchIncidentById(42).first)!;
      expect(after.description, 'Уборка завершена');
      expect(after.gisSummary, summary);
      expect(await db.select(db.pendingChanges).get(), isEmpty);
      expect(await db.select(db.offlineOutbox).get(), isEmpty);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'Суть, тема и заметка в журнале и карточке, 320 px, $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Widget wrap(Widget child) => MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );
        await tester.pumpWidget(
          wrap(
            IncidentCard(
              title: 'Проблема на придомовой территории',
              statusText: 'Завершён',
              location: '',
              timestamp: '',
              isStatusActive: false,
              affectedPopulationCount: 0,
              gisAppeal: IncidentResponse.fromJson(json),
              description: summary,
            ),
          ),
        );
        expect(find.text(summary), findsOneWidget);
        expect(find.text(topic), findsOneWidget);
        expect(find.text(original), findsNothing);
        expect(tester.takeException(), isNull);
        for (final note in [summary, manual]) {
          await tester.pumpWidget(
            wrap(
              IncidentDescriptionCard(
                topic: topic,
                summary: summary,
                description: note,
                source: 'pulse',
              ),
            ),
          );
          expect(find.text('Суть обращения'), findsOneWidget);
          expect(find.text('Pulse AI'), findsOneWidget);
          expect(find.text(topic), findsOneWidget);
          expect(find.text(summary), findsOneWidget);
          expect(
            find.text(manual),
            note == manual ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
