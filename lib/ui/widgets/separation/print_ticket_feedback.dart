import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/routing/app_router.dart';
import 'package:data7_expedicao/core/theme/app_colors.dart';
import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/domain/models/separate_consultation_model.dart';
import 'package:data7_expedicao/presentation/coordinators/separation_print_coordinator.dart';
import 'package:data7_expedicao/ui/widgets/common/feedback/action_feedback.dart';

void showPrintResult(ScaffoldMessengerState messenger, PrintTicketResult result, {required VoidCallback configure}) {
  switch (result) {
    case PrintTicketNoPrinterConfigured():
      messenger.showMessage(
        'Nenhuma impressora padrão configurada para impressão.',
        color: AppColors.warning,
        action: SnackBarAction(label: 'Configurar', onPressed: configure),
      );
    case PrintTicketSent(:final printer):
      messenger.showMessage(
        'Impressão enviada para ${printer.name} (${printer.ip}:${printer.port}).',
        color: AppColors.info,
      );
    case PrintTicketFailed(:final message):
      messenger.showMessage(message, color: AppColors.warning);
    case PrintTicketError():
      messenger.showFailure('Erro ao imprimir separação. Tente novamente.');
  }
}

Future<void> printSeparation(
  BuildContext context,
  SeparationPrintCoordinator coordinator,
  SeparateConsultationModel separation,
) async {
  try {
    final result = await coordinator.printSeparationTicket(
      codEmpresa: separation.codEmpresa,
      codSepararEstoque: separation.codSepararEstoque,
    );
    if (!context.mounted) return;
    showPrintResult(
      ScaffoldMessenger.of(context),
      result,
      configure: () {
        if (context.mounted) context.push(AppRouter.printerConfig);
      },
    );
  } catch (error, stack) {
    AppLogger.error('Erro ao imprimir separação', tag: 'SeparationPrint', error: error, stackTrace: stack);
    if (context.mounted) ScaffoldMessenger.of(context).showFailure('Erro ao imprimir separação. Tente novamente.');
  }
}
