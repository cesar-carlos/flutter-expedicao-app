import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:data7_expedicao/core/utils/app_logger.dart';
import 'package:data7_expedicao/ui/widgets/common/index.dart';
import 'package:data7_expedicao/ui/widgets/app_drawer/index.dart';
import 'package:data7_expedicao/presentation/viewmodels/home_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/home/index.dart';
import 'package:data7_expedicao/di/locator.dart';
import 'package:data7_expedicao/core/theme/app_fonts.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) {
        final viewModel = locator<HomeViewModel>();
        unawaited(
          viewModel.initialize().catchError((Object e, StackTrace s) {
            AppLogger.warning(
              'Falha ao inicializar HomeViewModel',
              tag: 'HomeScreen',
              error: e,
              stackTrace: s,
            );
          }),
        );
        return viewModel;
      },
      child: Scaffold(
        key: const Key('home_scaffold'),
        appBar: CustomAppBar.withUserInfo(title: 'Data7 Expedição', replaceWithUserName: true, showSocketStatus: true),
        drawer: const AppDrawer(),
        body: Consumer<HomeViewModel>(
          builder: (context, homeViewModel, child) {
            if (homeViewModel.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            return Column(
              children: [
                // Header com boas-vindas
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        homeViewModel.welcomeMessage,
                        style: AppFonts.inter(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        homeViewModel.subtitleMessage,
                        style: AppFonts.inter(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                // Grid de opções
                const Expanded(child: HomeMenuGrid()),
              ],
            );
          },
        ),
      ),
    );
  }
}
