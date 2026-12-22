import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/theme/status_colors.dart';
import 'package:data7_expedicao/domain/models/expedition_cart_route_internship_consultation_model.dart';
import 'package:data7_expedicao/domain/models/situation/expedition_situation_model.dart';
import 'package:data7_expedicao/domain/services/i_socket_connection_port.dart';
import 'package:data7_expedicao/presentation/viewmodels/socket_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/common/custom_app_bar.dart';
import 'package:data7_expedicao/ui/widgets/common/expedition_status_chip.dart';
import 'package:data7_expedicao/ui/widgets/common/filters/filter_icon_button.dart';
import 'package:data7_expedicao/ui/widgets/separate_items/cart_item_card/cart_item_card_header.dart';
import 'package:data7_expedicao/ui/widgets/separation_title_with_connection_status.dart';

class _Socket extends SocketViewModel {
  @override
  bool get isSessionEndedByServer => true;
  @override
  SocketConnectionState get connectionState => SocketConnectionState.disconnected;
}

class _Cart extends Fake implements ExpeditionCartRouteInternshipConsultationModel {
  @override
  int get codCarrinho => 123456;
  @override
  String get nomeCarrinho => 'Carrinho';
  @override
  ExpeditionSituation get situacao => ExpeditionSituation.separando;
}

void main() {
  for (final width in [320.0, 360.0]) {
    for (final scale in [1.0, 1.5]) {
      for (final probe in ['header', 'bar']) {
        testWidgets('should fit the $probe at width $width and text scale $scale', (t) async {
          await t.binding.setSurfaceSize(Size(width, 640));
          addTearDown(() => t.binding.setSurfaceSize(null));
          final vm = _Socket();
          addTearDown(vm.dispose);
          final screen = probe == 'header'
              ? Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: CartItemCardHeader(
                      cart: _Cart(),
                      isActive: true,
                      isFinalized: false,
                      situationColor: ExpeditionSituation.separando.color,
                    ),
                  ),
                )
              : Scaffold(
                  appBar: CustomAppBar(
                    title: const SeparationTitleWithConnectionStatus(),
                    showSocketStatus: false,
                    leading: IconButton(onPressed: () {}, icon: const Icon(Icons.arrow_back)),
                    actions: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(onPressed: () {}, icon: const Icon(Icons.print_outlined)),
                          FilterIconButton(active: false, onPressed: () {}, tooltip: 'Filtros'),
                          IconButton(onPressed: () {}, icon: const Icon(Icons.refresh)),
                        ],
                      ),
                    ],
                  ),
                );
          await t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(size: Size(width, 640), textScaler: TextScaler.linear(scale)),
                child: ChangeNotifierProvider<SocketViewModel>.value(value: vm, child: screen),
              ),
            ),
          );
          expect(t.takeException(), isNull);
          if (probe == 'header') {
            expect(find.text('#123456'), findsOneWidget);
            expect(find.text('Separando'), findsOneWidget);
          } else {
            expect(find.text('Sessão encerrada'), findsOneWidget);
            expect(find.byTooltip('Filtros').hitTestable(), findsOneWidget);
          }
        });
      }
    }
  }
  testWidgets('should preserve the same foreground contrast in all status variants', (tester) async {
    for (final status in ExpeditionSituation.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ExpeditionStatusChip.document(status),
                ExpeditionStatusChip.cart(status, icon: Icons.play_circle_outline),
                ExpeditionStatusChip.grid(status),
              ],
            ),
          ),
        ),
      );
      final labels = tester.widgetList<Text>(find.text(status.description)).toList();
      expect(labels, hasLength(3));
      final foreground = labels.first.style!.color!;
      for (final label in labels) {
        expect(label.style!.color, foreground);
      }
      final light = foreground.computeLuminance() + 0.05;
      final dark = status.color.computeLuminance() + 0.05;
      expect(light > dark ? light / dark : dark / light, greaterThanOrEqualTo(4.5));
    }
  });
}
