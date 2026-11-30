import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/ui/widgets/auth/index.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [const SizedBox(height: 36), const RegisterForm()],
          ),
        ),
      ),
    );
  }
}
