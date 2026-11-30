import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/index.dart';
import 'package:data7_expedicao/presentation/viewmodels/profile_viewmodel.dart';
import 'package:data7_expedicao/core/localization/localization_extensions.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isNavigatingAway = false;

  /// Bug DDDDDDD: rastreia a ultima mensagem de erro mostrada para
  /// evitar dialog duplicado.
  ///
  /// `_handleViewModelState` e chamado SINCRONAMENTE no builder do
  /// Consumer (anti-pattern, mas envolto em addPostFrameCallback).
  /// O ProfileViewModel pode notificar varias vezes mesmo enquanto
  /// state == ProfileState.error (ex.: campos sendo digitados, foto
  /// removida, etc.). Cada notificacao re-disparava o ErrorDialog,
  /// causando dialogs empilhados na tela. O usuario tinha que fechar
  /// N dialogs para ver o conteudo.
  ///
  /// Agora so mostramos o dialog se `errorMessage` mudou desde a
  /// ultima vez que mostramos.
  String? _lastShownErrorMessage;

  @override
  void initState() {
    super.initState();

    _currentPasswordController.addListener(_onFieldChanged);
    _newPasswordController.addListener(_onFieldChanged);
    _confirmPasswordController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    // Item 9: remove os listeners antes de descartar os controllers.
    _currentPasswordController.removeListener(_onFieldChanged);
    _newPasswordController.removeListener(_onFieldChanged);
    _confirmPasswordController.removeListener(_onFieldChanged);
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Consumer<ProfileViewModel>(
      builder: (context, viewModel, child) {
        if (mounted && !_isNavigatingAway) {
          _handleViewModelState(context, viewModel);
        }

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            await _handleBack(viewModel);
          },
          child: Scaffold(
            appBar: CustomAppBar.withoutSocket(
              title: context.l10n.profileTitle,
              elevation: 0,
              backgroundColor: colorScheme.surface,
              foregroundColor: colorScheme.onSurface,
              leading: IconButton(
                onPressed: () => _handleBack(viewModel),
                icon: Icon(Icons.arrow_back, color: colorScheme.onSurface),
                tooltip: 'Voltar',
              ),
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ProfileHeader(viewModel: viewModel),

                    const SizedBox(height: 24),

                    if (viewModel.currentUser != null) UserInfoChips(user: viewModel.currentUser!),

                    const SizedBox(height: 32),

                    PasswordSection(
                      viewModel: viewModel,
                      currentPasswordController: _currentPasswordController,
                      newPasswordController: _newPasswordController,
                      confirmPasswordController: _confirmPasswordController,
                    ),

                    const SizedBox(height: 40),

                    ProfileSaveButton(
                      viewModel: viewModel,
                      hasChanges: _hasChanges(viewModel),
                      onSave: () => _handleSave(viewModel),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  bool _hasChanges(ProfileViewModel viewModel) {
    final hasPhotoChange = viewModel.selectedPhoto != null;
    final hasPhotoRemoval = viewModel.photoWasRemoved;

    final hasCurrentPassword = _currentPasswordController.text.trim().isNotEmpty;
    final hasNewPassword = _newPasswordController.text.trim().isNotEmpty;
    final hasConfirmPassword = _confirmPasswordController.text.trim().isNotEmpty;

    final hasPasswordChange = hasCurrentPassword || hasNewPassword || hasConfirmPassword;

    return hasPhotoChange || hasPhotoRemoval || hasPasswordChange;
  }

  void _handleViewModelState(BuildContext context, ProfileViewModel viewModel) {
    if (!mounted || _isNavigatingAway) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isNavigatingAway) return;

      switch (viewModel.state) {
        case ProfileState.success:
          if (_isNavigatingAway) return;
          _isNavigatingAway = true;

          final successMsg = viewModel.successMessage ?? context.l10n.profileSaved;

          viewModel.resetState();
          _clearPasswordFields();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(successMsg),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.all(16),
              duration: const Duration(seconds: 3),
            ),
          );

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              context.go('/home');
            }
          });
          break;
        case ProfileState.error:
          final errorMsg = viewModel.errorMessage;
          if (errorMsg != null && errorMsg != _lastShownErrorMessage) {
            _lastShownErrorMessage = errorMsg;
            unawaited(
              ErrorDialog.showServerError(
                context,
                message: context.l10n.profileError,
                details: errorMsg,
                showRetryButton: false,
              ).catchError((Object e, StackTrace s) {
                AppLogger.warning(
                  'Falha ao exibir dialog de erro do perfil',
                  tag: 'ProfileScreen',
                  error: e,
                  stackTrace: s,
                );
              }),
            );
          }
          break;
        default:
          // Quando o estado deixa de ser error, limpamos o tracking
          // para que um proximo erro IGUAL ao anterior possa ser mostrado.
          _lastShownErrorMessage = null;
          break;
      }
    });
  }

  Future<void> _handleSave(ProfileViewModel viewModel) async {
    if (_formKey.currentState?.validate() ?? false) {
      final success = await viewModel.saveProfile();
      if (success) {}
    }
  }

  Future<void> _handleBack(ProfileViewModel viewModel) async {
    final hasChanges = _hasChanges(viewModel);

    if (hasChanges) {
      final shouldDiscard = await DiscardChangesDialog.show(context);
      if (shouldDiscard == true) {
        _discardChanges(viewModel);
        if (mounted) {
          context.go('/home');
        }
      }
    } else {
      context.go('/home');
    }
  }

  void _clearPasswordFields() {
    _currentPasswordController.clear();
    _newPasswordController.clear();
    _confirmPasswordController.clear();
  }

  void _discardChanges(ProfileViewModel viewModel) {
    viewModel.setSelectedPhoto(null);

    _clearPasswordFields();

    viewModel.setCurrentPassword(null);
    viewModel.setNewPassword(null);
    viewModel.setConfirmPassword(null);
  }
}
