import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/domain/models/user/app_user_consultation.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/ui/widgets/user_selection/users_list_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/user_api_exception.dart';
import 'package:data7_expedicao/domain/models/user_system/user_system_list_page.dart';
import 'package:data7_expedicao/domain/repositories/user_repository.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/presentation/viewmodels/user_selection_viewmodel.dart';
import '../../mocks/user_system_model_mock.dart';

class _Users implements UserSystemRepository {
  late UserSystemListPage page;
  final profile = Completer<UserSystemModel?>();
  final lookups = <(int?, int)>[];
  @override
  Future<UserSystemModel?> getUserById(int codUsuario, {int? codEmpresa, bool refreshQueue = false}) {
    lookups.add((codEmpresa, codUsuario));
    return profile.future;
  }

  UserApiException? error;
  @override
  Future<UserSystemListPage> getUsers({int? codEmpresa, Situation? apenasAtivos, Pagination? pagination}) async {
    if (error case final failure?) throw failure;
    return page;
  }

  @override
  Future<UserSystemListPage> searchUsersByName(
    String nome, {
    int? codEmpresa,
    Situation apenasAtivos = Situation.ativo,
    Pagination? pagination,
  }) => getUsers();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Login implements UserRepository {
  final linked = <AppUser>[];
  @override
  Future<AppUserConsultation> putAppUser(AppUser appUser, {bool linkOperator = false}) async {
    expect(linkOperator, isTrue);
    linked.add(appUser);
    return AppUserConsultation.fromJson(appUser.toJson());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  UserSystemModel operator(int company) => UserSystemModel.fromJson({
    ...createTestUserSystem().toMap(),
    'NomeUsuario': 'Ana',
    'CodEmpresa': company,
    'NomeEmpresa': 'Loja $company',
    'CodLoginApp': null,
  });

  testWidgets('should distinguish the same user in two companies across pages', (tester) async {
    final repo = _Users()
      ..page = UserSystemListPage(users: [operator(1)], total: 21, success: true, invalidItemCount: 19);
    final vm = UserSelectionViewModel(repo, _Login());
    final scroll = ScrollController();
    final search = TextEditingController();
    addTearDown(vm.dispose);
    addTearDown(scroll.dispose);
    addTearDown(search.dispose);
    await vm.loadAllUsers();
    repo.page = UserSystemListPage(users: [operator(1), operator(2)], total: 21, success: true);
    await vm.loadMoreUsers();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UsersListWidget(viewModel: vm, scrollController: scroll, searchController: search),
        ),
      ),
    );
    expect(find.text('Empresa 1 Loja 1'), findsOneWidget);
    expect(find.text('Empresa 2 Loja 2'), findsOneWidget);
  });

  for (final scenario in ['ok', 'company', 'logout', 'linked']) {
    test('should verify the selected company before the first link ($scenario)', () async {
      final repo = _Users();
      final login = _Login();
      final vm = UserSelectionViewModel(repo, login);
      addTearDown(vm.dispose);
      vm.initialize(AppUser(codLoginApp: 9, ativo: Situation.ativo, nome: 'Ana'));
      vm.selectUser(operator(2));
      final pending = vm.confirmUserSelection();
      vm.selectUser(operator(1));
      expect(await vm.confirmUserSelection(), isFalse);
      expect(repo.lookups, [(2, 1)]);
      if (scenario == 'logout') SessionGeneration.advance();
      repo.profile.complete(
        UserSystemModel.fromJson({
          ...operator(scenario == 'company' ? 1 : 2).toMap(),
          if (scenario == 'linked') 'CodLoginApp': 10,
        }),
      );
      expect(await pending, scenario == 'ok');
      expect(login.linked.map((u) => u.userSystemModel?.codEmpresa), scenario == 'ok' ? [2] : isEmpty);
    });
  }

  test('should expose partial data and keep pagination when received page is full', () async {
    final user = createTestUserSystem();
    final repo = _Users()..page = UserSystemListPage(users: [user], total: 30, success: true, invalidItemCount: 19);
    final vm = UserSelectionViewModel(repo, _Login());
    addTearDown(vm.dispose);
    await vm.loadAllUsers();
    expect(vm.users, [user]);
    expect(vm.errorMessage, contains('Lista incompleta'));
    expect(vm.hasMoreData, isTrue);
    expect(vm.isUserAvailable(user), isFalse);
    vm.selectUser(user);
    expect(vm.selectedUser, isNull);
  });

  test('should leave loading with an actionable error when user parsing fails', () async {
    final repo = _Users()..error = UserApiException('Resposta contém registros inválidos. Tente novamente.');
    final vm = UserSelectionViewModel(repo, _Login());
    addTearDown(vm.dispose);
    await vm.searchUsers('Joao');
    expect(vm.state, UserSelectionState.loaded);
    expect(vm.errorMessage, repo.error!.message);
    expect(vm.users, isEmpty);
  });
}
