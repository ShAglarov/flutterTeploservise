import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/annual/screens.dart';

Map<String, dynamic> _document() => {
  'mode': 'simple',
  'capital': false,
  'cashflow': false,
  'fields': {'name': 'Учебная УК', 'policy': 'Было'},
  'amounts': {
    '1150': ['10', '20', ''],
  },
  'codes': {'1150': '1150'},
  'refs': {'1150': '1'},
};

void main() {
  test('Независимые изменения в одной строке и общая правка', () {
    final base = _document();
    final local = _document();
    final remote = _document();
    local['amounts']['1150'][0] = '001 230';
    remote['amounts']['1150'][1] = '0';
    local['fields']['policy'] = remote['fields']['policy'] = '';
    remote['codes']['1150'] = '1160';
    local['refs']['1150'] = '2.1';

    final result = mergeAnnualReports(
      base: base,
      local: local,
      remote: remote,
    )!;
    expect(result['amounts']['1150'], ['001 230', '0', '']);
    expect(result['codes']['1150'], '1160');
    expect(result['refs']['1150'], '2.1');
    expect(result['fields']['policy'], '');

    result['amounts']['1150'][2] = '13';
    result['fields']['name'] = 'Новое название';
    expect(base, _document());
    expect(remote['amounts']['1150'], ['10', '0', '']);
    expect(remote['fields']['name'], 'Учебная УК');
    expect(local['amounts']['1150'], ['001 230', '20', '']);
  });

  test('Нужен выбор для каждой спорной ячейки, включая очистку', () {
    final base = _document();
    final local = _document();
    final remote = _document();
    local['amounts']['1150'] = ['', '21', '-5'];
    remote['amounts']['1150'] = ['11', '22', '-5'];
    local['fields']['policy'] = 'Местная';
    remote['fields']['policy'] = 'Новая';
    local['refs']['1150'] = '2';
    remote['refs']['1150'] = '3';
    final choices = <AnnualCell, bool>{};
    Map<String, dynamic>? resolve() => mergeAnnualReports(
      base: base,
      local: local,
      remote: remote,
      chooseLocal: choices,
    );
    expect(resolve(), isNull);
    choices[(block: 'amounts', key: '1150', column: 0)] = true;
    choices[(block: 'amounts', key: '1150', column: 1)] = false;
    choices[(block: 'fields', key: 'policy', column: null)] = true;
    expect(resolve(), isNull);
    choices[(block: 'refs', key: '1150', column: null)] = false;
    final result = resolve()!;
    expect(result['amounts']['1150'], ['', '22', '-5']);
    expect(result['fields']['policy'], 'Местная');
    expect(result['refs']['1150'], '3');
  });

  test('Смена формы или состава граф исключает объединение', () {
    for (final change in [
      {'mode': 'full'},
      {'capital': true},
      {'cashflow': true},
      {
        'amounts': {
          '1150': ['10', '20'],
        },
      },
      {
        'fields': {'name': 'Учебная УК', 'other': ''},
      },
    ]) {
      final modified = {..._document(), ...change};
      expect(
        mergeAnnualReports(
          base: _document(),
          local: _document(),
          remote: modified,
        ),
        isNull,
      );
      expect(
        mergeAnnualReports(
          base: _document(),
          local: modified,
          remote: modified,
        ),
        isNull,
      );
    }
  });
}
