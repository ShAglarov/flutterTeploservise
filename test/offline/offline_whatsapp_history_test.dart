import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/services/offline_blob_store.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/whatsapp_broadcast_service.dart';

import 'fake_adapter.dart';

void main() {
  late AppDatabase db;
  late OfflineCacheStore store;
  late WhatsappBroadcastService service;
  late FakeAdapter adapter;
  late Dio dio;

  Future<void> seed(String name, List<Map<String, dynamic>> rows) async {
    await store.putRecords(name, [
      for (final r in rows)
        OfflineRecord(
          '${r['id']}',
          r,
          parentId: OfflineCacheStore.parentFor(name, r),
        ),
    ]);
    final section = OfflineCacheStore.warmSection(name)!;
    await store.saveRevision(section, {
      'watermark': 'v1',
      'count': rows.length,
    });
    await store.markWarmed(section);
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = OfflineCacheStore(db, organizationId: 7);
    adapter = FakeAdapter();
    dio = fakeDio(adapter)
      ..interceptors.add(OfflineCacheInterceptor(() => store, () => true));
    service = WhatsappBroadcastService(dio);
  });

  tearDown(() async {
    dio.close();
    await db.close();
    expect(adapter.calls, isEmpty);
  });

  test(
    'Без снимка нет ложной нулевой статистики и неполной переписки',
    () async {
      await seed(OfflineCollections.whatsappConversation, [
        {'id': 1},
      ]);
      await expectLater(
        service.getDialogDetail(1),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        service.fetchMonthlyReport(),
        throwsA(isA<DioException>()),
      );
      await seed(OfflineCollections.whatsappMessage, []);
      expect((await service.getDialogDetail(1)).messages, isEmpty);
    },
  );

  test('Снимок сохраняет расшифровку и ссылку, скачивание не кэширует звук', () async {
    const url = '/api/v1/whatsapp/dialogs/1/messages/20/audio';
    await seed(OfflineCollections.whatsappConversation, [
      {'id': 1},
    ]);
    await seed(OfflineCollections.whatsappMessage, [
      {
        'id': 20,
        'conversation_id': 1,
        'text': '[Голосовое сообщение] Застрял лифт',
        'audio_url': url,
        'audio_content_type': 'audio/ogg',
        'audio_size': 3,
      },
    ]);
    final message = (await service.getDialogDetail(1)).messages.single;
    expect(message.text, '[Голосовое сообщение] Застрял лифт');
    expect(message.audio, (url: url, mime: 'audio/ogg', size: 3));

    late RequestOptions request;
    final online = fakeDio(adapter)
      ..interceptors.add(OfflineCacheInterceptor(() => store, () => false))
      ..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        request = options;
        handler.resolve(Response<List<int>>(
          requestOptions: options,
          data: [1, 2, 3],
          statusCode: 200,
          headers: Headers.fromMap({Headers.contentTypeHeader: ['audio/ogg']}),
        ), true);
      }));
    addTearDown(online.close);
    final bytes = await WhatsappBroadcastService(online).downloadAudio(
      group: false,
      chatId: 1,
      messageId: message.id,
      audio: message.audio!,
      m4a: false,
      cancelToken: CancelToken(),
    );
    expect(bytes, [1, 2, 3]);
    final key = OfflineCacheInterceptor.cacheKey(request);
    expect(await OfflineBlobStore(db).get('http:$key'), isNull);
    expect(await store.getHttp(key), isNull);
  });

  test('Жильцы по ЛС, счётчики, поиск и порядок сообщений в чате', () async {
    await seed(OfflineCollections.whatsappConversation, [
      {
        'id': 1,
        'account_id': 8,
        'state': 'bot_active',
        'unread_count': 3,
        'contact_name': 'Семён',
        'last_message_at': '2026-12-10T12:15:00+03:00',
      },
      {
        'id': 2,
        'account_id': 9,
        'state': 'closed',
        'unread_count': 5,
        'last_message_at': '2026-12-10T09:30:00Z',
      },
      {'id': 3, 'state': 'bot_active', 'unread_count': 1},
      {'id': 4, 'account_id': 10, 'state': 'closed', 'unread_count': 0},
    ]);
    await seed(OfflineCollections.whatsappMessage, [
      for (final id in [20, 10, 30])
        {
          'id': id,
          'conversation_id': id == 30 ? 3 : 1,
          'text': 'Сообщение $id',
        },
    ]);
    final page = await service.listDialogs(
      residentsOnly: true,
      filter: 'unread',
      search: 'сем',
    );
    expect(page.items.single.id, 1);
    expect(page.summary.nonResidentsCount, 1);
    expect(page.summary.totalUnreadCount, 8);
    expect(page.summary.activeDialogsCount, 2);
    final active = await service.listDialogs(residentsOnly: true, limit: 1);
    expect(active.items.single.id, 2);
    expect(active.summary.totalUnreadCount, 8);
    expect((await service.getDialogDetail(1)).messages.map((m) => m.id), [
      10,
      20,
    ]);
    expect(await store.installedProjections({'whatsapp_dialog'}, full: false), {
      OfflineCollections.whatsappConversation,
      OfflineCollections.whatsappMessage,
    });
  });

  test('При наличии сети диалоги сразу показывают новые сообщения с сервера', () async {
    await seed(OfflineCollections.whatsappConversation, [
      {'id': 1, 'state': 'bot_active', 'unread_count': 0},
    ]);
    await store.markWarmed('all');
    final server = FakeAdapter()
      ..on('GET', '/api/v1/whatsapp/dialogs', (_) => const FakeReply(200, {
        'items': [{'id': 1, 'unread_count': 2}],
        'summary': {'total_unread_count': 2},
      }));
    final online = fakeDio(server)
      ..interceptors.add(OfflineCacheInterceptor(
        () => store, () => false, revalidate: (_) async {},
      ));
    addTearDown(online.close);
    final page = await WhatsappBroadcastService(online).listDialogs();
    expect(page.items.single.unreadCount, 2);
    expect(page.summary.totalUnreadCount, 2);
    expect(server.calls, hasLength(1));
  });

  test('Офлайн считаются только контакты ГИС из снимка получателей WhatsApp', () async {
    const extra = {
      'id': 1,
      'account_id': 1,
      'phone': '+79990000001',
      'relation_type': 'gis_owner_match',
      'wa_opted_in': true,
      'wa_unsubscribed': false,
    };
    await seed(OfflineCollections.whatsappDelivery, []);
    await seed(OfflineCollections.whatsappCampaign, []);
    await seed(OfflineCollections.whatsappDirectory, [
      {
        'id': 1,
        'account_id': 1,
        'has_phone': true,
        'phone_source': 'extra_phone',
        'phone': extra['phone'],
        'phones_count': 1,
        'extra_phones': [extra],
        'wa_opted_in': true,
        'wa_unsubscribed': false,
      },
      {'id': 2, 'account_id': 2, 'has_phone': false, 'phones_count': 0},
    ]);
    // Само наличие совпадения в карточке Л/С не меняет список для рассылки.
    await seed(OfflineCollections.accountPhone, [
      {...extra, 'id': 2, 'account_id': 2, 'phone': '+79990000002', 'wa_opted_in': false},
    ]);
    final page = await service.fetchRecipients();
    expect(page.withPhoneCount, 1);
    expect(page.optedInCount, 1);
    expect(page.coldCount, 0);
    expect(page.items.single.accountId, 1);
    expect(page.items.single.phonesCount, 1);
    expect(page.items.single.extraPhones.single.isGisOwnerMatch, isTrue);
    expect(page.items.single.phoneSource, 'extra_phone');
    expect(await db.select(db.offlineOutbox).get(), isEmpty);
  });

  test('Настройка организации и уникальные номера ГИС в офлайн-снимке', () async {
    await seed(OfflineCollections.whatsappDelivery, []);
    await seed(OfflineCollections.whatsappCampaign, []);
    const direct = {
      'phone': '+70000000001',
      'gis_owner_match_direct': true,
      'relation_type': 'gis_owner_match',
    };
    const policy = {
      'gis_policy_version': 2,
      'allow_gis_owner_match_without_consent': true,
    };
    await seed(OfflineCollections.whatsappDirectory, [
      {
        ...policy,
        'id': 1, 'account_id': 1, 'has_phone': true, 'phone': '+70000000000',
        'wa_opted_in': true,
        'extra_phones': [
          direct,
          {...direct, 'phone': '+70000000002'},
          {...direct, 'phone': '+70000000003', 'wa_unsubscribed': true},
          {...direct, 'phone': '+70000000004', 'wa_opted_in': true},
        ],
      },
      {
        ...policy,
        ...direct,
        'id': 2, 'account_id': 2, 'has_phone': true,
        'phone': '80000000001', 'extra_phones': [direct],
      },
      {
        ...policy,
        'id': 3, 'account_id': 3, 'has_phone': true,
        'phone': '+70000000005', 'wa_unsubscribed': true,
      },
    ]);
    final page = await service.fetchRecipients(limit: 1);
    expect(page.gisPolicyVersion, 2);
    expect(page.allowGisOwnerMatchWithoutConsent, isTrue);
    expect(page.gisOwnerMatchCount, 2);
    expect(page.optedInCount, 1);
    expect(page.unsubscribedCount, 1);
    expect(page.coldCount, 0);
    expect((await service.fetchMonthlyReport()).notSentAccountIds, [1, 2]);
    expect(await store.installedProjections({'whatsapp_settings'}, full: false),
        {OfflineCollections.whatsappDirectory});
    await expectLater(
      service.fetchRecipients(allowGisOwnerMatchWithoutConsent: false),
      throwsA(isA<DioException>()),
    );
    await seed(OfflineCollections.whatsappDirectory, [
      {'id': 3, 'account_id': 3, 'has_phone': true, 'gis_policy_version': 3,
        'allow_gis_owner_match_without_consent': false},
    ]);
    await expectLater(service.fetchRecipients(), throwsA(isA<DioException>()));
    await expectLater(service.fetchMonthlyReport(), throwsA(isA<DioException>()));
  });

  group('История рассылки', () {
    const month = '2025-09';
    setUp(() async {
      await seed(OfflineCollections.whatsappDirectory, [
        for (final id in [1, 2, 3, 4])
          {
            'id': id,
            'account_id': id,
            'location_id': 5,
            'phone': '8900000000$id',
            'has_phone': true,
            'debt_amount': id * 100.25,
            'is_off_balance': id == 4,
          },
      ]);
      await seed(OfflineCollections.whatsappCampaign, [
        {'id': 17, 'month': month, 'title': 'Сентябрь'},
        {'id': 18, 'month': month, 'dry_run': true},
      ]);
      await seed(OfflineCollections.whatsappEvent, [
        {'id': 8, 'campaign_id': 17},
        {'id': 9, 'campaign_id': 18},
      ]);
      await seed(OfflineCollections.whatsappDelivery, [
        for (final id in [1, 2, 3, 4])
          {
            'id': id,
            'campaign_id': id == 3 ? 18 : 17,
            'month': id == 4 ? '2025-10' : month,
            'account_id': id,
            'phone': '+7900000000$id',
            'dry_run': id == 3,
            'status': id == 2 ? 'failed' : 'sent',
          },
      ]);
    });
    test(
      'Счёт и телефон дают одну доставку, учитываются фильтры и период',
      () async {
        final page = await service.fetchRecipients(statsMonth: month);
        expect(page.total, 3);
        expect(page.totalDebt, 601.50);
        expect(page.sentThisMonthAccountsCount, 1);
        expect(page.items.last.sentThisMonthCount, 1);
        final filtered = await service.fetchRecipients(
          statsMonth: month,
          onlyNotSentThisMonth: true,
          debtMax: 250,
        );
        expect(filtered.items.single.accountId, 2);
        final report = await service.fetchMonthlyReport(
          month: month,
          deliveryStatus: 'skipped_or_failed',
        );
        expect(report.items.single.accountId, 2);
        expect(report.summary.sentMessagesCount, 1);
        expect(report.notSentAccountIds, [3]);
        final dry = await service.fetchMonthlyReport(
          month: month,
          includeDryRun: true,
        );
        expect(dry.summary.sentAccountsCount, 2);
        expect(dry.notSentAccountIds, isEmpty);
        expect(
          await store.installedProjections({'payment_document'}, full: false),
          {OfflineCollections.whatsappDirectory},
        );
      },
    );
    test('Страницы, действия и фильтр статуса одной кампании', () async {
      final page = await service.getCampaignDetail(17, skip: 1, limit: 1);
      expect(page.recipientsTotal, 3);
      expect(page.recipients.single.id, 2);
      expect(page.events.single.id, 8);
      expect(
        (await service.getCampaignDetail(
          17,
          statusFilter: 'failed',
        )).recipientsTotal,
        1,
      );
      expect(
        await store.installedProjections({'whatsapp_campaign'}, full: false),
        {
          OfflineCollections.whatsappCampaign,
          OfflineCollections.whatsappDirectory,
          OfflineCollections.whatsappEvent,
          OfflineCollections.whatsappDelivery,
        },
      );
    });
  });
}
