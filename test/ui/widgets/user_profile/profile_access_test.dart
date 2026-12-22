import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/profile_access.dart';

import 'package:data7_expedicao/l10n/app_localizations.dart';
import 'package:data7_expedicao/presentation/viewmodels/profile_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/profile_action_buttons.dart';

class _Profile extends Fake implements ProfileViewModel {
  @override
  ProfileState state = ProfileState.idle;
}

void main() {
  testWidgets('should use the same save action and lock both buttons when saving the profile', (tester) async {
    final model = _Profile();
    var saves = 0;
    Widget app(bool changed) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ProfileActionButtons(
          viewModel: model,
          onSave: () {
            saves++;
          },
          onBack: () => fail('back'),
          hasChanges: changed,
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    expect(find.text('Nenhuma alteração'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
    await tester.pumpWidget(app(true));
    await tester.tap(find.byIcon(Icons.save));
    expect(saves, 1);
    model.state = ProfileState.loading;
    await tester.pumpWidget(app(true));
    expect(find.text('Salvando...'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
  });

  test('should count linked sectors and only granted entries when summarizing permissions', () {
    final access = ProfileAccess(
      UserSystemModel.fromJson({
        'NomeSetorEstoque': 'Separação',
        'NomeSetorConferencia': 'Conferência',
        'PermiteSepararForaSequencia': 'S',
        'ExcluiCarrinhoOutroUsuario': 'S',
        'SalvaCarrinhoOutroUsuario': 'N',
      }),
    );
    expect(access.linkedSectors, 2);
    expect(access.granted, 2);
    expect(access.permissions, hasLength(11));
    expect(access.permissions.where((entry) => entry.hasPermission), hasLength(access.granted));
  });
  test('should have empty totals when corporate data is absent', () {
    final access = ProfileAccess(null);
    expect(access.permissions, isEmpty);
    expect(access.granted, 0);
    expect(access.linkedSectors, 0);
  });
}
