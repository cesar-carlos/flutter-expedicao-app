import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/domain/services/session_generation.dart';
import 'package:data7_expedicao/domain/models/pagination/pagination.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user_system/user_system_list_page.dart';
import 'package:data7_expedicao/domain/repositories/user_system_repository.dart';
import 'package:data7_expedicao/data/dtos/user_system_list_response_dto.dart';
import 'package:data7_expedicao/data/services/user_system_api_service.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';

class UserSystemRepositoryImpl implements UserSystemRepository {
  final UserSystemApiService _apiService;

  /// Cria uma instância do repositório
  ///
  /// [apiService] - Serviço de API para comunicação HTTP (opcional para testes)
  UserSystemRepositoryImpl({UserSystemApiService? apiService}) : _apiService = apiService ?? UserSystemApiService();
  @override
  Future<Map<String, dynamic>> getUserSystemInfo(int codUsuario) async {
    final user = await getUserById(codUsuario);
    if (user == null) {
      throw UserApiException('Usuário não encontrado', statusCode: 404);
    }
    return user.toMap();
  }

  @override
  Future<UserSystemListPage> getUsers({int? codEmpresa, Situation? apenasAtivos, Pagination? pagination}) async {
    try {
      final dto = await _apiService.getUsers(
        codEmpresa: codEmpresa,
        apenasAtivos: apenasAtivos,
        pagination: pagination,
      );
      return _toListPage(dto);
    } on UserApiException {
      // Preservar exceção específica da API
      rethrow;
    } catch (e) {
      throw UserApiException('Erro interno no repositório: $e');
    }
  }

  @override
  Future<UserSystemModel?> getUserById(int codUsuario, {int? codEmpresa, bool refreshQueue = false}) async {
    final generation = SessionGeneration.current;
    SessionGeneration.check(generation);
    try {
      final user = await _apiService.getUserById(codUsuario, codEmpresa: codEmpresa, refreshQueue: refreshQueue);

      SessionGeneration.check(generation);
      return user;
    } on UserApiException {
      // Preservar exceção específica da API
      rethrow;
    } catch (e) {
      throw UserApiException('Erro interno no repositório: $e');
    }
  }

  @override
  Future<UserSystemListPage> searchUsersByName(
    String nome, {
    int? codEmpresa,
    Situation apenasAtivos = Situation.ativo,
    Pagination? pagination,
  }) async {
    try {
      final dto = await _apiService.searchUsersByName(
        nome,
        codEmpresa: codEmpresa,
        apenasAtivos: apenasAtivos,
        pagination: pagination,
      );
      return _toListPage(dto);
    } on UserApiException {
      // Preservar exceção específica da API
      rethrow;
    } catch (e) {
      throw UserApiException('Erro interno no repositório: $e');
    }
  }

  /// Converte o DTO interno de `data/` para o modelo de dominio na fronteira,
  /// preservando todos os campos e a semantica de sucesso/erro.
  UserSystemListPage _toListPage(UserSystemListResponseDto dto) {
    return UserSystemListPage(
      users: dto.users,
      invalidItemCount: dto.invalidItemCount,
      total: dto.total,
      page: dto.page,
      limit: dto.limit,
      totalPages: dto.totalPages,
      success: dto.success,
      message: dto.message,
    );
  }
}
