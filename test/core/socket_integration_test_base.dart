import 'package:flutter_test/flutter_test.dart';

import 'package:data7_expedicao/core/network/socket_config.dart';
import 'package:data7_expedicao/domain/models/api_config.dart';

/// Classe base para testes de integração que usam Socket.IO
abstract class SocketIntegrationTestBase {
  /// Configuração padrão para testes
  static ApiConfig get testConfig => ApiConfig(
    apiUrl: 'localhost',
    apiPort: const int.fromEnvironment('TEST_SOCKET_PORT', defaultValue: 3001),
    useHttps: false,
    lastUpdated: DateTime.now(),
  );

  /// Inicializa o ambiente de teste com Socket.IO
  static Future<void> setupSocket() async {
    // Inicializa o socket
    SocketConfig.initialize(testConfig);

    await SocketConfig.connect();
  }

  /// Limpa recursos do socket após os testes
  static Future<void> tearDownSocket() async {
    SocketConfig.dispose();
    await Future.delayed(const Duration(milliseconds: 500));
  }

  /// Aguarda a conclusão de uma operação
  static Future<void> waitForOperation() async {
    await Future.delayed(const Duration(seconds: 3));
  }
}
