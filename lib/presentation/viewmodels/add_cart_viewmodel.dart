import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:data7_expedicao/core/results/index.dart';
import 'package:data7_expedicao/core/services/audio_service.dart';
import 'package:data7_expedicao/domain/repositories/basic_repository.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_params.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_model.dart';
import 'package:data7_expedicao/domain/repositories/basic_consultation_repository.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_cart_situation_model.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_failure.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_params.dart';
import 'package:data7_expedicao/domain/usecases/start_separation/start_separation_usecase.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_usecase.dart';
import 'package:data7_expedicao/domain/usecases/add_cart/add_cart_success.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_query.dart';
import 'package:data7_expedicao/domain/models/pagination/query_builder.dart';
import 'package:data7_expedicao/domain/models/expedition_origem_model.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';

class AddCartViewModel extends ChangeNotifier {
  final int codEmpresa;
  final int codSepararEstoque;

  final AddCartUseCase _addCartUseCase;
  final BasicConsultationRepository<ExpeditionCartConsultationModel> _cartConsultationRepository;
  final BasicRepository<ExpeditionCartRouteModel> _cartRouteRepository;
  final StartSeparationUseCase _startSeparationUseCase;
  final AudioService _audioService;

  bool _isScanning = false;
  bool _isAdding = false;
  ExpeditionCartConsultationModel? _scannedCart;
  String? _errorMessage;
  Timer? _autoAddTimer;
  int _countdownSeconds = 0;
  int _autoAddGeneration = 0;
  bool _disposed = false;
  int _successCounter = 0;
  AddCartSuccess? _lastAddSuccess;

  AddCartViewModel({
    required this.codEmpresa,
    required this.codSepararEstoque,
    AddCartUseCase? addCartUseCase,
    BasicConsultationRepository<ExpeditionCartConsultationModel>? cartConsultationRepository,
    BasicRepository<ExpeditionCartRouteModel>? cartRouteRepository,
    StartSeparationUseCase? startSeparationUseCase,
    AudioService? audioService,
  }) : _addCartUseCase = addCartUseCase ?? locator<AddCartUseCase>(),
       _cartConsultationRepository =
           cartConsultationRepository ?? locator<BasicConsultationRepository<ExpeditionCartConsultationModel>>(),
       _cartRouteRepository = cartRouteRepository ?? locator<BasicRepository<ExpeditionCartRouteModel>>(),
       _startSeparationUseCase = startSeparationUseCase ?? locator<StartSeparationUseCase>(),
       _audioService = audioService ?? locator<AudioService>();

  bool get isScanning => _isScanning;
  bool get isAdding => _isAdding;
  bool get hasCartData => _scannedCart != null;
  bool get hasError => _errorMessage != null;
  bool get canAddCart =>
      _lastAddSuccess == null &&
      _scannedCart?.ativo == Situation.ativo &&
      _scannedCart?.situacao == ExpeditionCartSituation.liberado;
  int get countdownSeconds => _countdownSeconds;
  bool get isCountdownActive => _autoAddTimer != null && _autoAddTimer!.isActive;
  int get successCounter => _successCounter;
  AddCartSuccess? get lastAddSuccess => _lastAddSuccess;

  ExpeditionCartConsultationModel? get scannedCart => _scannedCart;
  String? get errorMessage => _errorMessage;

  Future<void> scanBarcode(String barcode) async {
    if (_disposed) return;
    if (barcode.isEmpty) return;
    if (_isScanning || _isAdding || _lastAddSuccess != null) return;

    _isScanning = true;
    _errorMessage = null;
    _scannedCart = null;
    _lastAddSuccess = null;
    _stopAutoAddCountdown();

    _safeNotifyListeners();

    try {
      final query = QueryBuilder().equals('CodEmpresa', codEmpresa).equals('CodigoBarras', barcode);

      final carts = await _cartConsultationRepository.selectConsultation(query);

      if (carts.isNotEmpty &&
          (carts.length != 1 ||
              carts.single.codEmpresa != codEmpresa ||
              carts.single.codCarrinho <= 0 ||
              carts.single.codigoBarras != barcode ||
              carts.single.ativo != Situation.ativo)) {
        _setError('Carrinho inativo ou leitura divergente. Confira a empresa e o código de barras.');
        _audioService.playError();
        return;
      }
      if (carts.isNotEmpty) {
        _scannedCart = carts.first;
        _lastAddSuccess = null;
        _audioService.playBarcodeScan();
        _startAutoAddCountdown(notifyInitialState: false);
      } else {
        _scannedCart = null;
        _lastAddSuccess = null;
        _stopAutoAddCountdown();
        _errorMessage = 'Carrinho não encontrado com o código de barras informado.';
        _audioService.playError();
      }
    } catch (e, stackTrace) {
      AppLogger.error('Erro ao buscar carrinho', tag: 'AddCartViewModel', error: e, stackTrace: stackTrace);
      _scannedCart = null;
      _lastAddSuccess = null;
      _stopAutoAddCountdown();
      _errorMessage = AppFailure.forUser(e, fallback: 'Erro ao buscar carrinho. Tente novamente.');
      _audioService.playError();
    } finally {
      _isScanning = false;
      _safeNotifyListeners();
    }
  }

  Future<bool> addCartToSeparation() async {
    if (_disposed) return false;
    if (_isScanning || _isAdding || _lastAddSuccess != null) return false;

    if (_scannedCart == null) {
      _setError('Nenhum carrinho foi escaneado.');
      return false;
    }

    if (!canAddCart) {
      _setError('Carrinho deve estar na situação LIBERADO para ser adicionado à separação.');
      return false;
    }

    final scanned = _scannedCart;

    _stopAutoAddCountdown();
    _isAdding = true;
    _errorMessage = null;
    _safeNotifyListeners();

    try {
      int? routeCode;
      final existingCartRouteResult = await _checkExistingCartRoute();

      if (existingCartRouteResult.isSuccess()) {
        routeCode = existingCartRouteResult.getOrNull()?.codCarrinhoPercurso;
      } else {
        final failure = existingCartRouteResult.exceptionOrNull();
        if (failure == null) {
          _setError('Erro ao verificar percurso. Tente novamente.');
          _audioService.playError();
          return false;
        }
        if (failure is DataFailure && failure.code == 'NOT_FOUND') {
          routeCode = await _startSeparation();
          if (routeCode == null) return false;
        } else {
          _setError(AppFailure.forUser(failure, fallback: 'Erro ao verificar percurso. Tente novamente.'));
          _audioService.playError();
          return false;
        }
      }

      if (_disposed || scanned == null || !identical(scanned, _scannedCart)) return false;
      final params = AddCartParams(
        codEmpresa: codEmpresa,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: codSepararEstoque,
        codCarrinho: scanned.codCarrinho,
        scannedCart: scanned,
        codCarrinhoPercurso: routeCode,
      );

      _scannedCart = null;
      final result = await _addCartUseCase.call(params);
      return await result.fold(
        (success) {
          _lastAddSuccess = success;
          _audioService.playCartAddSuccess();
          _successCounter++;
          return true;
        },
        (failure) {
          _lastAddSuccess = null;
          _errorMessage = AppFailure.forUser(failure, fallback: 'Erro ao adicionar carrinho. Tente novamente.');
          _audioService.playError();
          return false;
        },
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro inesperado ao adicionar carrinho',
        tag: 'AddCartViewModel',
        error: e,
        stackTrace: stackTrace,
      );
      _lastAddSuccess = null;
      _errorMessage = AppFailure.forUser(e, fallback: 'Erro ao adicionar carrinho. Tente novamente.');
      _audioService.playError();
      return false;
    } finally {
      _isAdding = false;
      _safeNotifyListeners();
    }
  }

  Future<Result<ExpeditionCartRouteModel>> _checkExistingCartRoute() async {
    try {
      final cartRoutes = await _cartRouteRepository.select(
        ExpeditionCartRouteQuery.activeByOrigin(
          codEmpresa: codEmpresa,
          origem: ExpeditionOrigem.separacaoEstoque,
          codOrigem: codSepararEstoque,
        ),
      );

      if (cartRoutes.isNotEmpty) {
        if (cartRoutes.length != 1) {
          return Failure(DataFailure(message: 'Mais de um percurso aberto. Confira a separação.'));
        }
        return Success(cartRoutes.single);
      }

      return Failure(DataFailure.notFound('Percurso de carrinho'));
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro ao verificar carrinho percurso existente',
        tag: 'AddCartViewModel',
        error: e,
        stackTrace: stackTrace,
      );
      return Failure(DataFailure.repository(e));
    }
  }

  Future<int?> _startSeparation() async {
    try {
      final params = StartSeparationParams(
        codEmpresa: codEmpresa,
        origem: ExpeditionOrigem.separacaoEstoque,
        codOrigem: codSepararEstoque,
      );

      final result = await _startSeparationUseCase.call(params);
      return await result.fold((success) => success.codCarrinhoPercurso, (failure) {
        final message =
            failure is StartSeparationFailure && failure.type == StartSeparationFailureType.separationAlreadyStarted
            ? 'Outro setor já iniciou esta separação. Toque em Adicionar novamente para incluir seu carrinho.'
            : AppFailure.forUser(failure, fallback: 'Erro ao iniciar separação. Tente novamente.');
        _setError(message);
        return null;
      });
    } catch (e, stackTrace) {
      AppLogger.error(
        'Erro inesperado ao iniciar separação',
        tag: 'AddCartViewModel',
        error: e,
        stackTrace: stackTrace,
      );
      _setError(AppFailure.forUser(e, fallback: 'Erro ao iniciar separação. Tente novamente.'));
      return null;
    }
  }

  void clearScannedData() {
    _stopAutoAddCountdown();
    _scannedCart = null;
    _lastAddSuccess = null;
    _errorMessage = null;
    _safeNotifyListeners();
  }

  void _startAutoAddCountdown({bool notifyInitialState = true}) {
    _stopAutoAddCountdown();

    if (!canAddCart) return;

    final generation = ++_autoAddGeneration;
    _countdownSeconds = 5;
    if (notifyInitialState) {
      _safeNotifyListeners();
    }

    _autoAddTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed || generation != _autoAddGeneration) {
        timer.cancel();
        return;
      }

      _countdownSeconds--;

      if (_countdownSeconds <= 0) {
        _stopAutoAddCountdown();
        if (!_disposed) {
          // Bug MMM: erro do future fire-and-forget agora vai para o log
          // em vez de virar uncaught exception silenciosa. addCartToSeparation
          // ja seta _errorMessage internamente em caso de falha — aqui so
          // garantimos que excecoes inesperadas nao escapem para o root zone.
          unawaited(
            addCartToSeparation().catchError((Object e, StackTrace s) {
              AppLogger.error(
                'Erro inesperado em addCartToSeparation (auto)',
                tag: 'AddCartViewModel',
                error: e,
                stackTrace: s,
              );
              return false;
            }),
          );
        }
      } else {
        _safeNotifyListeners();
      }
    });
  }

  void _stopAutoAddCountdown() {
    _autoAddGeneration++;
    _autoAddTimer?.cancel();
    _autoAddTimer = null;
    _countdownSeconds = 0;
  }

  void cancelAutoAdd() {
    final hadCountdown = _autoAddTimer != null || _countdownSeconds != 0;
    _stopAutoAddCountdown();
    if (hadCountdown) {
      _safeNotifyListeners();
    }
  }

  void _setError(String message) {
    if (!_disposed) {
      _errorMessage = message;
      notifyListeners();
    }
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopAutoAddCountdown();
    super.dispose();
  }
}
