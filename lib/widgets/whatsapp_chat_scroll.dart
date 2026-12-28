import 'package:flutter/material.dart';

/// Результат отправки и ошибки загрузки не меняют высоту ленты.
class WhatsappChatNotice extends StatelessWidget {
  const WhatsappChatNotice({
    super.key,
    required this.message,
    required this.color,
  });

  final String? message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = message;
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(12) * 1.4,
      child: text == null
          ? null
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Tooltip(
                message: text,
                triggerMode: TooltipTriggerMode.tap,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.3, color: color),
                ),
              ),
            ),
    );
  }
}
