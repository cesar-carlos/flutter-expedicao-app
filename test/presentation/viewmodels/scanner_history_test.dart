import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/presentation/viewmodels/scanner_viewmodel.dart';

void main() {
  testWidgets('should remove only the selected scan after another scan with the same code', (tester) async {
    final vm = ScannerViewModel();
    addTearDown(vm.dispose);
    vm.addFullCode('A');
    final original = vm.scanHistory.single;
    vm.addFullCode('B');
    vm.addFullCode('A');
    final recent = vm.scanHistory.first;
    vm.removeFromHistory(original);
    expect(vm.scanHistory.map((entry) => entry.code), ['A', 'B']);
    expect(vm.scanHistory.first, same(recent));
    vm.removeFromHistory(original);
    expect(vm.scanHistory.length, 2);
  });
  testWidgets('should retain scans received after opening the clear confirmation, including after eviction', (
    tester,
  ) async {
    final vm = ScannerViewModel();
    addTearDown(vm.dispose);
    for (var i = 0; i < 50; i++) {
      vm.addFullCode('$i');
    }
    final before = vm.scanHistory;
    vm.addFullCode('0');
    vm.removeFromHistory(before.last);
    expect(vm.scanHistory.length, 50);
    vm.removeConfirmedHistory(before);
    expect(vm.scanHistory.single.code, '0');
  });
}
