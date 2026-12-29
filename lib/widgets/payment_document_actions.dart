import 'package:flutter/material.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';

enum DocumentAction {
  qrTransfers('Сверка переводов по QR', Icons.qr_code_rounded),
  reconcile('Сверка по чекам', Icons.document_scanner_outlined),
  diagnostics('Диагностика', Icons.monitor_heart_outlined),
  offBalance('Снятые с баланса', Icons.inventory_2_outlined),
  cashier('Инструкция кассира', Icons.menu_book_outlined),
  accountant('Инструкция бухгалтера', Icons.library_books_outlined),
  export('Экспорт', Icons.ios_share_rounded),
  excel('Excel (.xlsx)', Icons.table_chart_outlined, 'excel'),
  pdf('PDF таблица', Icons.picture_as_pdf_outlined, 'pdf'),
  personal('Досудебное (личное)', Icons.person_outline, 'dosudebnoye'),
  common('Досудебное (общее)', Icons.groups_outlined, 'obshee-dosudebnoye'),
  court(
    'Заявление на судебный приказ (DOCX)',
    Icons.balance_rounded,
    'court-order',
  ),
  baosna('Экспорт БАОСНА', Icons.folder_open_outlined),
  xml('БАОСНА (XML)', Icons.code_rounded, 'baosna-xml'),
  json('БАОСНА (JSON)', Icons.data_object_rounded, 'baosna-json'),
  xls('БАОСНА (XLS)', Icons.grid_on_outlined, 'baosna-xls');

  const DocumentAction(this.label, this.icon, [this.format]);
  final String label;
  final IconData icon;
  final String? format;

  Key get key => switch (this) {
    offBalance => const Key('payment_docs_off_balance_btn'),
    _ => Key('payment_docs_${name}_btn'),
  };

  bool allowed(PermissionSnapshot permissions, {required bool hasUk}) =>
      switch (this) {
        qrTransfers => permissions.canReviewQrPayments(hasUk: hasUk),
        reconcile =>
          permissions.hasPermission(PermissionKey.receiptReconcileScan) ||
              permissions.hasPermission(PermissionKey.receiptReconcileRead),
        diagnostics => permissions.hasPermission(
          PermissionKey.receiptReconcileRead,
        ),
        offBalance || cashier || accountant => true,
        _ => permissions.hasReportAccess,
      };
}

typedef DocumentActionGroups = Map<String, List<DocumentAction>>;

DocumentActionGroups documentActions(
  PermissionSnapshot permissions, {
  required bool mobile,
  required bool hasUk,
}) => {
  'Документы': [
    for (final action in [
      DocumentAction.qrTransfers,
      DocumentAction.reconcile,
      DocumentAction.diagnostics,
      DocumentAction.offBalance,
    ])
      if (action.allowed(permissions, hasUk: hasUk)) action,
    if (mobile && permissions.hasReportAccess) DocumentAction.export,
  ],
  'Справка': [DocumentAction.cashier, DocumentAction.accountant],
};

const documentExports = {
  'Таблицы': [DocumentAction.excel, DocumentAction.pdf],
  'Взыскание и суд': [
    DocumentAction.personal,
    DocumentAction.common,
    DocumentAction.court,
  ],
  'Обмен данными': [DocumentAction.baosna],
};

const baosnaFormats = {
  'Формат файла': [DocumentAction.xml, DocumentAction.json, DocumentAction.xls],
};

Widget _actionRow(
  BuildContext context,
  DocumentAction action, {
  bool busy = false,
}) {
  final colors = Theme.of(context).colorScheme;
  final ink = busy ? Theme.of(context).disabledColor : colors.onSurfaceVariant;
  final isBaosna = action == DocumentAction.baosna;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(action.icon, color: ink, size: 21),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                busy ? 'Идёт экспорт…' : action.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: busy ? ink : colors.onSurface,
                ),
              ),
              if (isBaosna)
                Text(
                  'XML / JSON / XLS',
                  style: TextStyle(fontSize: 13, color: ink),
                ),
            ],
          ),
        ),
        if (!busy && (isBaosna || action == DocumentAction.export))
          Icon(Icons.chevron_right_rounded, color: ink, size: 20),
      ],
    ),
  );
}

Widget _heading(BuildContext context, String label) => Semantics(
  header: true,
  child: Text(
    label,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  ),
);

List<PopupMenuEntry<DocumentAction>> documentPopup(
  BuildContext context,
  DocumentActionGroups groups,
) => [
  for (final section in groups.entries) ...[
    if (section.key != groups.keys.first) const PopupMenuDivider(),
    PopupMenuItem<DocumentAction>(
      enabled: false,
      height: 32,
      child: _heading(context, section.key),
    ),
    for (final action in section.value)
      PopupMenuItem<DocumentAction>(
        key: action.key,
        value: action,
        child: _actionRow(context, action),
      ),
  ],
];

Future<DocumentAction?> showDocumentActions(
  BuildContext context,
  String title,
  DocumentActionGroups groups, {
  bool exporting = false,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<DocumentAction>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    barrierColor: Colors.black54,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    clipBehavior: Clip.antiAlias,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .85,
      maxWidth: 560,
    ),
    builder: (ctx) => _DocumentActionsSheet(
      title: title,
      groups: groups,
      exporting: exporting,
    ),
  );
}

class _DocumentActionsSheet extends StatefulWidget {
  final String title;
  final DocumentActionGroups groups;
  final bool exporting;

  const _DocumentActionsSheet({
    required this.title,
    required this.groups,
    required this.exporting,
  });

  @override
  State<_DocumentActionsSheet> createState() => _DocumentActionsSheetState();
}

class _DocumentActionsSheetState extends State<_DocumentActionsSheet> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final hPad = isNarrow ? 16.0 : 20.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final sectionInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final iconInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final handleInk =
        isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final dividerColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final closeBg =
        isDark ? const Color(0xFF253047) : const Color(0xFFE2E8F0);
    final closeInk =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);
    final formatBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFEFF6FF);
    final formatBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final formatInk =
        isDark ? const Color(0xFFBFDBFE) : const Color(0xFF0052B4);
    final disabledInk = theme.disabledColor;
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();

    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, 10, isNarrow ? 10 : 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: handleInk,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          widget.title,
                          softWrap: true,
                          style: (theme.textTheme.titleLarge ?? baseBody)
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: titleInk,
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Закрыть',
                      style: IconButton.styleFrom(
                        backgroundColor: closeBg,
                        foregroundColor: closeInk,
                        minimumSize: const Size(38, 38),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: dividerColor),
          Flexible(
            child: Scrollbar(
              controller: _scrollCtrl,
              thumbVisibility: true,
              child: SingleChildScrollView(
                key: const Key('payment_docs_action_sheet'),
                controller: _scrollCtrl,
                padding: const EdgeInsets.only(top: 6, bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final section in widget.groups.entries) ...[
                      if (section.key != widget.groups.keys.first)
                        Divider(
                          height: 14,
                          thickness: 1,
                          indent: hPad,
                          endIndent: hPad,
                          color: dividerColor,
                        ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 6, hPad + 4, 2),
                        child: Semantics(
                          header: true,
                          child: Text(
                            section.key,
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: sectionInk,
                            ),
                          ),
                        ),
                      ),
                      for (final action in section.value)
                        Builder(
                          builder: (_) {
                            final busy =
                                widget.exporting &&
                                action == DocumentAction.export;
                            final isBaosna = action == DocumentAction.baosna;
                            final hasSubmenu =
                                !busy &&
                                (isBaosna || action == DocumentAction.export);
                            final rowIconInk = busy ? disabledInk : iconInk;

                            return Semantics(
                              button: true,
                              child: InkWell(
                                key: action.key,
                                onTap: busy
                                    ? null
                                    : () => Navigator.pop(context, action),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  padding: EdgeInsets.fromLTRB(
                                    hPad,
                                    9,
                                    hPad + 4,
                                    9,
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        child: Icon(
                                          action.icon,
                                          color: rowIconInk,
                                          size: 21,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              busy
                                                  ? 'Идёт экспорт…'
                                                  : action.label,
                                              softWrap: true,
                                              style: baseBody.copyWith(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w500,
                                                height: 1.3,
                                                color: busy
                                                    ? disabledInk
                                                    : titleInk,
                                              ),
                                            ),
                                            if (isBaosna)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 4,
                                                ),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: formatBg,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                    border: Border.all(
                                                      color: formatBorder,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'XML / JSON / XLS',
                                                    softWrap: true,
                                                    style: baseBody.copyWith(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      height: 1.25,
                                                      color: formatInk,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (hasSubmenu) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: formatBg,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: formatBorder,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.chevron_right_rounded,
                                            color: formatInk,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
