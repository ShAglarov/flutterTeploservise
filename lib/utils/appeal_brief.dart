/// All comparisons are for display only. Preserve the letter and the staff
/// note in storage exactly as received, including deliberate line breaks.
typedef AppealBrief = ({String summary, String note, String? label});

typedef GeneratedAppealBrief = ({
  String topic,
  String summary,
  String? description,
  String updatedAt,
});

bool preparingAppealBrief(String? source) =>
    source == 'pending' || source == 'processing';

final _spaces = RegExp(r'\s+');
final _htmlBreak = RegExp(
  r'<\s*(?:br\s*/?|/\s*(?:div|p|tr|li))\s*>',
  caseSensitive: false,
);
final _htmlTag = RegExp(r'<[^>]+>');

String _plain(String value) => value
    .replaceAll(_htmlBreak, ' ')
    .replaceAll(_htmlTag, '')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll(_spaces, ' ')
    .trim();

// Older imports shortened the highest-scoring sentence to 210 characters,
// sometimes dropping the greeting and rewriting only the first word.
final _request = RegExp(
  r'^(прошу|просим|просьба|просит) ',
  caseSensitive: false,
);
final _greeting = RegExp(
  r'^(?:(?:здравствуйте|добры[йе] (?:день|вечер)|доброе утро)[!,.\s]+)+',
  caseSensitive: false,
);
final _sentenceBoundary = RegExp(r'[.!?]\s');

String _comparison(String text) => text
    .toLowerCase()
    .replaceFirst(_greeting, '')
    .replaceFirst(_request, 'просит ');

bool _isExcerpt(String value, String original) {
  if (value.endsWith('…') || value.endsWith('...')) {
    return original.length > value.length || value.length >= 100;
  }
  // A short literal problem like “Лифт не работает” is already useful.
  if (value.length < 100) return false;
  if (original.isEmpty) return false;
  final candidate = _comparison(value);
  final letter = _comparison(original);
  // Keep new local briefs built from several complete sentences. A single
  // long copied sentence or unfinished prefix is not a condensed account.
  return letter == candidate ||
      (letter.startsWith(candidate) &&
          (!_sentenceBoundary.hasMatch(candidate) ||
              !RegExp(r'[.!?]$').hasMatch(candidate)));
}

AppealBrief appealBrief({
  required bool isAppeal,
  String? description,
  String? summary,
  String? original,
  String? source,
}) {
  final note = description?.trim() ?? '';
  if (!isAppeal) return (summary: '', note: note, label: null);
  final raw = summary?.trim() ?? '';
  final plainSummary = _plain(raw);
  final letter = _plain(original ?? '');
  final plainNote = _plain(note);
  // The legacy description column can mirror either the HTML-stripped
  // original or the automatic summary, including an invalid old excerpt.
  final separateNote = plainNote != plainSummary && plainNote != letter;
  final brief = _isExcerpt(plainSummary, letter) ? '' : raw;
  final label = switch (source) {
    _ when preparingAppealBrief(source) =>
      brief.isEmpty ? 'Суть готовится' : 'Pulse AI уточняет',
    _ when brief.isEmpty => 'Краткая суть пока недоступна',
    'pulse' => 'Pulse AI',
    _ => 'Из текста обращения',
  };
  return (summary: brief, note: separateNote ? note : '', label: label);
}
