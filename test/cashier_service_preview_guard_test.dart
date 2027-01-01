import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_operation_panel.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';

void main() {
  for (final offline in [false, true]) {
    testWidgets(
      'Оплата по услуге ждёт расчёт только в сети, offline=$offline',
      (t) async {
        final dio = Dio();
        addTearDown(dio.close);
        final ready = Completer<void>();
        final writes = <RequestOptions>[];
        var previews = 0;
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) async {
              if (request.path.endsWith('/preview-operation')) {
                previews++;
                await ready.future;
              } else if (request.method == 'POST') {
                writes.add(request);
              }
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: <String, dynamic>{
                    'doc_id': 77,
                    'operation': 'pay',
                    'can_apply': true,
                    'totals_diff': {'new_debt_end': 0},
                  },
                  statusCode: 200,
                ),
              );
            },
          ),
        );
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              cashierFinanceEnabledProvider.overrideWithValue(false),
              isOfflineProvider.overrideWithValue(offline),
              canEditOfflineProvider.overrideWithValue(offline),
              outboxActorScopeProvider.overrideWithValue(
                const OutboxActorScope(organizationId: 1, userId: 2),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: CashierOperationPanel(
                    details: CashierDocumentDetails.fromJson({
                      'id': 77,
                      'account_id': 177,
                      'updated_at': '2027-01-01T10:00:00Z',
                      'period_date': '2027-01-01',
                      'services': [
                        {
                          'key': 'heating',
                          'label': 'Отопление',
                          'charged': 12.34,
                          'paid': 4.77,
                          'debt_end': 7.57,
                        },
                      ],
                      'totals': {
                        'debt_end': 7.57,
                        'charged': 12.34,
                        'paid': 4.77,
                      },
                    }),
                    canCreate: true,
                    canUpdate: true,
                    inBottomSheet: true,
                    initialPaySubMode: CashierPaySubMode.byService,
                    onOperationSuccess: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final amount = find.byKey(const Key('cashier_service_amount_field'));
        final button = find.byKey(const Key('cashier_sheet_submit_btn'));
        final note = find.byKey(const Key('cashier_note_field'));
        VoidCallback? submit() => t.widget<FilledButton>(button).onPressed;
        await t.enterText(amount, '0');
        await t.pump();
        final stale = submit()!;
        await t.enterText(amount, '7,57');
        await t.pump(const Duration(milliseconds: 90));
        if (offline) {
          expect(submit(), isNotNull);
          await t.pump(const Duration(milliseconds: 310));
          expect(submit(), isNotNull);
          ready.complete();
          await t.pumpAndSettle();
          expect(writes, isEmpty);
          return;
        }
        stale();
        await t.pump(const Duration(milliseconds: 189));
        expect(writes, isEmpty);
        expect(submit(), isNull);
        await t.pump(const Duration(milliseconds: 31));
        expect(previews, 1);
        await t.enterText(note, 'Учебный');
        stale();
        await t.pump();
        expect(writes, isEmpty);
        ready.complete();
        await t.pumpAndSettle();
        expect(writes, isEmpty);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(writes.single.data['paid_heating'], 7.57);
        expect(writes.single.data['note'], 'Учебный');
      },
    );
  }
}
