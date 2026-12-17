import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/constants/ui_constants.dart';
import 'package:data7_expedicao/core/results/app_failure.dart';
import 'package:data7_expedicao/core/routing/app_router.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/core/validation/common/socket_validation_helper.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/separate_item_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/cart_validation_service.dart';
import 'package:data7_expedicao/domain/services/i_user_session_service.dart';
import 'package:data7_expedicao/domain/services/picking_state_manager.dart';
import 'package:data7_expedicao/domain/usecases/get_separation_consultation/get_separation_consultation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_params.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_success.dart';
import 'package:data7_expedicao/domain/usecases/save_separation_cart/save_separation_cart_usecase.dart';
import 'package:data7_expedicao/presentation/coordinators/cart_separation_coordinator.dart';
import 'package:data7_expedicao/presentation/viewmodels/separation_items_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/dialog_routes.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_access_denied_dialog.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_cancel_confirmation_dialog.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_finalize_confirmation_dialog_content.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_finalize_result_dialogs.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_actions_bar.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_card_code_situation.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_card_header.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_group_info.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_sector_info.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_timeline_section.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_no_items_for_sector_dialog.dart';

class CartItemCard extends StatefulWidget {
  final ExpeditionCartRouteInternshipConsultationModel cartRouteInternshipConsultation;
  final SeparationItemsViewModel? viewModel;
  final CartSeparationCoordinator? coordinator;

  const CartItemCard({super.key, required this.cartRouteInternshipConsultation, this.viewModel, this.coordinator});

  @override
  State<CartItemCard> createState() => _CartItemCardState();
}

class _CartItemCardState extends State<CartItemCard> {
  DateTime? _lastSyncTime;
  String? _lastSyncKey;
  static const _minSyncInterval = Duration(seconds: 2);
  bool _isSaving = false;
  final _loading = DialogHandle();
  bool _actionPending = false;

  @override
  void dispose() {
    if (!_isSaving) _loading.dispose();
    super.dispose();
  }

  Future<void> _runAction(Future<void> Function(BuildContext) action) async {
    if (_actionPending || _isSaving || !DialogRoutes.current(context)) return;
    _actionPending = true;
    try {
      await action(context);
    } finally {
      _actionPending = false;
    }
  }

  late final CartSeparationCoordinator _coordinator =
      widget.coordinator ??
      CartSeparationCoordinator(
        userSessionService: locator<IUserSessionService>(),
        cartValidationService: locator<CartValidationService>(),
        getSeparationConsultationUseCase: locator<GetSeparationConsultationUseCase>(),
        saveSeparationCartUseCase: locator<SaveSeparationCartUseCase>(),
      );

  ExpeditionCartRouteInternshipConsultationModel? _resolveCurrentCart() {
    final viewModel = widget.viewModel;
    if (viewModel == null) {
      return widget.cartRouteInternshipConsultation;
    }

    return viewModel.getCartSnapshot(
      codEmpresa: widget.cartRouteInternshipConsultation.codEmpresa,
      codCarrinhoPercurso: widget.cartRouteInternshipConsultation.codCarrinhoPercurso,
      item: widget.cartRouteInternshipConsultation.item,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isActive = widget.cartRouteInternshipConsultation.ativo.code == 'S';
    final isFinalized = widget.cartRouteInternshipConsultation.dataFinalizacao != null;
    final situationColor = _getSituationColor(widget.cartRouteInternshipConsultation.situacao, colorScheme);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 2,
      shadowColor: situationColor.withValues(alpha: 0.2),
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(UIConstants.largeBorderRadius),
        side: BorderSide(color: situationColor.withValues(alpha: 0.4), width: 2),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(UIConstants.largeBorderRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [situationColor.withValues(alpha: 0.05), situationColor.withValues(alpha: 0.02)],
          ),
        ),
        padding: const EdgeInsets.all(UIConstants.defaultPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CartItemCardHeader(
              cart: widget.cartRouteInternshipConsultation,
              isActive: isActive,
              isFinalized: isFinalized,
              situationColor: situationColor,
            ),

            const SizedBox(height: UIConstants.defaultPadding),

            CartItemCardCodeSituation(cart: widget.cartRouteInternshipConsultation, situationColor: situationColor),

            const SizedBox(height: UIConstants.defaultPadding),

            CartItemTimelineSection(cart: widget.cartRouteInternshipConsultation, isFinalized: isFinalized),

            if (widget.cartRouteInternshipConsultation.nomeSetorEstoque != null) ...[
              const SizedBox(height: UIConstants.smallPadding),
              CartItemSectorInfo(cart: widget.cartRouteInternshipConsultation),
            ],

            if (widget.cartRouteInternshipConsultation.carrinhoAgrupadorCode.isNotEmpty) ...[
              const SizedBox(height: UIConstants.smallPadding),
              CartItemGroupInfo(cart: widget.cartRouteInternshipConsultation),
            ],

            const SizedBox(height: UIConstants.defaultPadding),
            CartItemActionsBar(
              cart: widget.cartRouteInternshipConsultation,
              situationColor: situationColor,
              isSaving: _isSaving,
              viewModel: widget.viewModel,
              onSeparate: () => _runAction(_onSeparateCart),
              onViewReadOnly: () => _onViewCartReadOnly(context),
              onView: () => _onViewCart(context),
              onFinalize: () => _onFinalizeCart(context),
              onShowCancelDialog: () => _runAction(_showCancelDialog),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onSeparateCart(BuildContext context) async {
    final currentCart = _resolveCurrentCart();
    if (currentCart == null) {
      _warnMissingCart();
      return;
    }
    final userModel = await _getUserModel();
    if (!context.mounted) return;
    final currentUserCode = userModel?.codUsuario;
    final userSectorCode = userModel?.codSetorEstoque;

    final accessValidation = _coordinator.validateAccess(
      currentUserCode: currentUserCode,
      cart: currentCart,
      userModel: userModel,
      accessType: CartAccessType.edit,
    );

    if (!accessValidation.canAccess) {
      if (context.mounted && accessValidation.cartOwnerName != null) {
        _showDifferentUserDialog(context, accessValidation.cartOwnerName!, actionLabel: 'separar');
      }
      return;
    }

    if (userSectorCode != null) {
      final localItems = widget.viewModel?.items ?? const <SeparateItemConsultationModel>[];
      if (localItems.isNotEmpty) {
        final hasItems = _coordinator.hasPendingItemsForUserSector(items: localItems, userSectorCode: userSectorCode);
        if (!hasItems) {
          try {
            if (!await _coordinator.hasEditableScans(currentCart, userSectorCode)) {
              if (context.mounted) _showNoItemsForSectorDialog(context, userSectorCode);
              return;
            }
          } catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppFailure.forUser(error, fallback: 'Não foi possível conferir as leituras do setor.')),
                ),
              );
            }
            return;
          }
        }
      }
    }

    if (context.mounted && await DialogRoutes.ready(context) && context.mounted) {
      if (!await _stillAuthorized(userModel, currentCart, CartAccessType.edit) ||
          !context.mounted ||
          !DialogRoutes.current(context)) {
        return;
      }
      final owner = ModalRoute.of(context);
      final router = GoRouter.of(context);
      final messenger = ScaffoldMessenger.of(context);
      final result = await context.push(AppRouter.cardPicking, extra: {'cart': currentCart, 'userModel': userModel});

      if (context.mounted && widget.viewModel != null && result != 'save_cart') {
        unawaited(_syncSeparationFromServer(context));
      }

      if (result == 'save_cart' && owner?.isCurrent == true) {
        if (messenger.mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Carrinho salvo com sucesso!'),
              backgroundColor: AppColors.success,
              duration: UIConstants.snackBarShortDuration,
            ),
          );
        }
        router.go(AppRouter.separation);
      }
    }
  }

  Future<void> _syncSeparationFromServer(BuildContext context) async {
    if (widget.viewModel == null) return;

    final syncKey =
        '${widget.cartRouteInternshipConsultation.codEmpresa}_${widget.cartRouteInternshipConsultation.codOrigem}';
    final now = DateTime.now();
    if (_lastSyncKey == syncKey && _lastSyncTime != null && now.difference(_lastSyncTime!) < _minSyncInterval) {
      return;
    }
    _lastSyncKey = syncKey;
    _lastSyncTime = now;

    final fresh = await _coordinator.fetchSeparation(
      codEmpresa: widget.cartRouteInternshipConsultation.codEmpresa,
      codSepararEstoque: widget.cartRouteInternshipConsultation.codOrigem,
    );
    if (!context.mounted) return;

    if (context.mounted) unawaited(widget.viewModel!.refreshWithSeparation(fresh));
  }

  Future<UserSystemModel?> _getUserModel() => _coordinator.getUserModel();

  void _warnMissingCart() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Carrinho indisponível. Atualize a lista.')));
  }

  Future<bool> _stillAuthorized(
    UserSystemModel? expected,
    ExpeditionCartRouteInternshipConsultationModel cart,
    CartAccessType action,
  ) async {
    if (!mounted) return false;
    try {
      final user = await _getUserModel();
      if (!mounted) return false;
      final current = _resolveCurrentCart();
      if (user != null &&
          user.codUsuario > 0 &&
          user.codUsuario == expected?.codUsuario &&
          user.codSetorEstoque == expected?.codSetorEstoque &&
          user.codEmpresa == expected?.codEmpresa &&
          user.ativo == expected?.ativo &&
          current != null &&
          current.codEmpresa == cart.codEmpresa &&
          current.codOrigem == cart.codOrigem &&
          current.codCarrinho == cart.codCarrinho &&
          current.codCarrinhoPercurso == cart.codCarrinhoPercurso &&
          current.item == cart.item &&
          current.codUsuarioInicio == cart.codUsuarioInicio &&
          current.situacao == cart.situacao &&
          _coordinator
              .validateAccess(currentUserCode: user.codUsuario, cart: current, userModel: user, accessType: action)
              .canAccess) {
        return true;
      }
    } catch (error, stack) {
      AppLogger.warning('Falha ao revalidar acesso ao carrinho', tag: 'CartItemCard', error: error, stackTrace: stack);
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Confira o operador e o carrinho antes de continuar.')));
    }
    return false;
  }

  void _showDifferentUserDialog(BuildContext context, String cartOwnerName, {required String actionLabel}) {
    if (!context.mounted) return;

    unawaited(
      DialogRoutes.show<void>(
        context: context,
        builder: (dialogContext) => CartAccessDeniedDialog(
          actionLabel: actionLabel,
          cartOwnerName: cartOwnerName,
          onClose: () => DialogRoutes.close(dialogContext),
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning(
          'Falha ao exibir dialog de acesso negado ao carrinho',
          tag: 'CartItemCard',
          error: e,
          stackTrace: s,
        );
      }),
    );
  }

  void _showNoItemsForSectorDialog(BuildContext context, int userSectorCode) {
    unawaited(
      DialogRoutes.show<void>(
        context: context,
        builder: (dialogContext) => CartNoItemsForSectorDialog(
          userSectorCode: userSectorCode,
          onClose: () => DialogRoutes.close(dialogContext),
        ),
      ).catchError((Object e, StackTrace s) {
        AppLogger.warning('Falha ao exibir dialog sem itens do setor', tag: 'CartItemCard', error: e, stackTrace: s);
      }),
    );
  }

  Future<bool> _onFinalizeCart(BuildContext context) async {
    if (_actionPending || _isSaving || !DialogRoutes.current(context)) return false;
    // A atualização da lista desmonta o cartão enquanto avisos ainda podem estar abertos.
    final page = Scaffold.of(context).context;
    final vm = widget.viewModel;
    setState(() => _isSaving = true);

    try {
      final socketValidation = SocketValidationHelper.validateSocketState();
      if (!socketValidation.isValid) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(socketValidation.errorMessage ?? 'Conexão não está pronta. Tente novamente.'),
              backgroundColor: AppColors.error,
              duration: UIConstants.snackBarMediumDuration,
            ),
          );
        }
        return false;
      }

      final currentCart = _resolveCurrentCart();
      if (currentCart == null) {
        _warnMissingCart();
        return false;
      }
      final userModel = await _getUserModel();

      if (!context.mounted) {
        return false;
      }

      final accessValidation = _coordinator.validateAccess(
        currentUserCode: userModel?.codUsuario,
        cart: currentCart,
        userModel: userModel,
        accessType: CartAccessType.save,
      );

      if (!accessValidation.canAccess) {
        if (context.mounted && accessValidation.cartOwnerName != null) {
          _showDifferentUserDialog(context, accessValidation.cartOwnerName!, actionLabel: 'salvar');
        }
        return false;
      }

      if (!await DialogRoutes.ready(context) || !context.mounted) return false;
      if (!await _stillAuthorized(userModel, currentCart, CartAccessType.save) ||
          !context.mounted ||
          !DialogRoutes.current(context)) {
        return false;
      }
      _showLoadingDialog(context);
      final params = SaveSeparationCartParams(
        codUsuarioInicio: currentCart.codUsuarioInicio,
        codCarrinho: currentCart.codCarrinho,
        codEmpresa: currentCart.codEmpresa,
        codCarrinhoPercurso: currentCart.codCarrinhoPercurso,
        itemCarrinhoPercurso: currentCart.item,
        codSepararEstoque: currentCart.codOrigem,
      );

      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted || !_loading.isShowing) return false;
      final outcome = await _coordinator.finalizeCart(
        params,
        confirm: (physical, shortages) async {
          _loading.close();
          if (!context.mounted || !await DialogRoutes.ready(context) || !context.mounted) return false;
          if (!await _stillAuthorized(userModel, currentCart, CartAccessType.save) || !context.mounted) return false;
          final confirmed = await _showFinalizeConfirmationDialog(context, params.codCarrinho, physical, shortages);
          if (!confirmed || !context.mounted || !DialogRoutes.current(context)) return false;
          _showLoadingDialog(context);
          await WidgetsBinding.instance.endOfFrame;
          return context.mounted &&
              _loading.isShowing &&
              await _stillAuthorized(userModel, currentCart, CartAccessType.save) &&
              _loading.isShowing;
        },
      );
      _loading.close();
      if (!page.mounted) return outcome is FinalizeCartSuccess;
      if (outcome is FinalizeCartFailure && outcome.failure?.code == 'SAVE_CANCELLED') return false;

      if (vm != null) unawaited(vm.refresh());
      if (outcome is FinalizeCartFailure) {
        await _showErrorDialog(page, outcome.failure ?? const BusinessFailure(message: 'Erro ao salvar carrinho.'));
        return false;
      }
      await _showSuccessDialog(page, params.codCarrinho, (outcome as FinalizeCartSuccess).success);
      return true;
    } on TimeoutException catch (e) {
      AppLogger.error('Timeout ao salvar carrinho', tag: 'CartItemCard', error: e);
      _loading.close();
      if (page.mounted) {
        await _showErrorDialog(
          page,
          const BusinessFailure(message: 'Tempo esgotado. Reabra o carrinho e confira o resultado.'),
        );
      }
      return false;
    } catch (e, stackTrace) {
      AppLogger.error('Erro inesperado ao salvar carrinho', tag: 'CartItemCard', error: e, stackTrace: stackTrace);
      _loading.close();
      if (page.mounted) {
        await _showErrorDialog(
          page,
          const BusinessFailure(
            message: 'Erro inesperado ao salvar carrinho. Confira o resultado antes de prosseguir.',
          ),
        );
      }
      return false;
    } finally {
      _loading.close();
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _onViewCart(BuildContext context) {
    if (!context.mounted) return;

    context.push(
      AppRouter.pickingProductsList,
      extra: {'filterType': 'completed', 'cart': widget.cartRouteInternshipConsultation},
    );
  }

  void _onViewCartReadOnly(BuildContext context) {
    if (!context.mounted) return;

    context.push(
      AppRouter.pickingProductsList,
      extra: {'filterType': 'completed', 'cart': widget.cartRouteInternshipConsultation, 'isReadOnly': true},
    );
  }

  Future<bool> _showFinalizeConfirmationDialog(BuildContext context, int cart, int physical, int shortages) async {
    if (!context.mounted) return false;

    final confirmed =
        await DialogRoutes.show<bool>(
          context: context,
          builder: (dialogContext) {
            return ListenableBuilder(
              listenable: locator<PickingStateManager>(),
              builder: (context, _) {
                final pickingState = locator<PickingStateManager>().pickingState;
                final hasPending = pickingState.hasAnyPendingOperations();
                final pendingCount = pickingState.getTotalPendingOperations();
                return CartFinalizeConfirmationDialogContent(
                  codCarrinho: cart,
                  physicalCount: physical,
                  shortageCount: shortages,
                  hasPending: hasPending,
                  pendingCount: pendingCount,
                  onCancel: () => DialogRoutes.close(dialogContext, false),
                  onConfirm: () => DialogRoutes.close(dialogContext, true),
                );
              },
            );
          },
        ).catchError((Object e, StackTrace s) {
          AppLogger.warning(
            'Falha ao exibir confirmação de finalização (carrinho)',
            tag: 'CartItemCard',
            error: e,
            stackTrace: s,
          );
          return false;
        });

    return confirmed ?? false;
  }

  void _showLoadingDialog(BuildContext context) {
    if (!context.mounted) return;

    unawaited(
      _loading
          .show(
            context,
            (_) => const AlertDialog(
              content: Row(
                children: [CircularProgressIndicator(), SizedBox(width: 16), Text('Finalizando carrinho...')],
              ),
            ),
          )
          .catchError((Object e, StackTrace s) {
            AppLogger.warning(
              'Falha ao exibir dialog de carregamento (finalizar carrinho)',
              tag: 'CartItemCard',
              error: e,
              stackTrace: s,
            );
          }),
    );
  }

  Future<void> _showSuccessDialog(BuildContext context, int codCarrinho, SaveSeparationCartSuccess success) async {
    if (!context.mounted) return;

    await DialogRoutes.show<void>(
      context: context,
      builder: (dialogContext) => CartFinalizeSuccessDialog(
        codCarrinho: codCarrinho,
        success: success,
        onOk: () => DialogRoutes.close(dialogContext),
      ),
    ).catchError((Object e, StackTrace s) {
      AppLogger.warning(
        'Falha ao exibir dialog de sucesso ao finalizar carrinho',
        tag: 'CartItemCard',
        error: e,
        stackTrace: s,
      );
    });
  }

  Future<void> _showErrorDialog(BuildContext context, AppFailure failure) async {
    if (!context.mounted) return;

    await DialogRoutes.show<void>(
      context: context,
      builder: (dialogContext) =>
          CartFinalizeErrorDialog(failure: failure, onOk: () => DialogRoutes.close(dialogContext)),
    ).catchError((Object e, StackTrace s) {
      AppLogger.warning(
        'Falha ao exibir dialog de erro ao finalizar carrinho',
        tag: 'CartItemCard',
        error: e,
        stackTrace: s,
      );
    });
  }

  Future<void> _showCancelDialog(BuildContext context) async {
    final currentCart = _resolveCurrentCart();
    if (currentCart == null) {
      _warnMissingCart();
      return;
    }
    final userModel = await _getUserModel();

    final accessValidation = _coordinator.validateAccess(
      currentUserCode: userModel?.codUsuario,
      cart: currentCart,
      userModel: userModel,
      accessType: CartAccessType.delete,
    );

    if (!accessValidation.canAccess) {
      if (context.mounted && accessValidation.cartOwnerName != null) {
        _showDifferentUserDialog(context, accessValidation.cartOwnerName!, actionLabel: 'cancelar');
      }
      return;
    }

    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final vm = widget.viewModel ?? context.read<SeparationItemsViewModel>();
    if (vm.isCancelling) return;
    final success = await vm.cancelCart(currentCart, (request) async {
      if (!context.mounted || !await DialogRoutes.ready(context) || !context.mounted) return false;
      if (request.operatorId != userModel?.codUsuario ||
          !await _stillAuthorized(userModel, currentCart, CartAccessType.delete) ||
          !context.mounted) {
        return false;
      }
      final confirmed =
          await DialogRoutes.show<bool>(
            context: context,
            builder: (dialog) => CartCancelConfirmationDialog(
              codCarrinho: request.stage.codCarrinho,
              nomeCarrinho: request.stage.nomeCarrinho,
              situacaoDescription: request.stage.situacao.description,
              marks: request.marks,
              onKeep: () => DialogRoutes.close(dialog, false),
              onConfirm: () => DialogRoutes.close(dialog, true),
            ),
          ) ??
          false;
      return confirmed && await _stillAuthorized(userModel, currentCart, CartAccessType.delete);
    });
    if (!messenger.mounted || (!success && vm.lastCancelError == null)) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success ? 'Carrinho #${currentCart.codCarrinho} cancelado.' : vm.lastCancelError ?? 'Confira o carrinho.',
        ),
        backgroundColor: success ? AppColors.success : errorColor,
      ),
    );
  }

  Color _getSituationColor(ExpeditionSituation situacao, ColorScheme colorScheme) {
    final cardSituation = ExpeditionSituation.fromCode(situacao.code);
    return cardSituation?.color ?? AppColors.grey;
  }
}
