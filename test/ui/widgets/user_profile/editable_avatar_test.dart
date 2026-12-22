import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/core/utils/avatar_utils.dart';
import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user/app_user.dart';
import 'package:data7_expedicao/presentation/viewmodels/profile_viewmodel.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/editable_avatar.dart';

const _pixel = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

class _Profile extends Fake implements ProfileViewModel {
  @override
  AppUser currentUser = AppUser(codLoginApp: 1, nome: 'Ana Silva', ativo: Situation.ativo, fotoUsuario: _pixel);
  @override
  File? selectedPhoto;
  @override
  bool photoWasRemoved = false;
}

void main() {
  testWidgets('should show the saved photo in the menu and profile until explicitly removed', (tester) async {
    final vm = _Profile();
    Widget profile() => MaterialApp(
      home: Scaffold(body: EditableAvatar(viewModel: vm)),
    );
    await tester.pumpWidget(profile());
    final image = tester.widget<Image>(find.byType(Image)).image as MemoryImage;
    expect(image.bytes, base64Decode(_pixel));
    await tester.pumpWidget(
      MaterialApp(
        home: AvatarUtils.buildAvatar(name: 'Ana Silva', photoBase64: _pixel, radius: 30),
      ),
    );
    expect((tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes, image.bytes);
    vm.photoWasRemoved = true;
    await tester.pumpWidget(profile());
    expect(find.byType(Image), findsNothing);
    expect(find.text('AS'), findsOneWidget);
  });

  testWidgets('should use initials for invalid images and prioritize the selected photo over saved data', (
    tester,
  ) async {
    final picked = MemoryImage(base64Decode(_pixel));
    Widget avatar(ImageProvider? selected) => MaterialApp(
      home: AvatarUtils.photoOrFallback(
        saved: 'not-valid!',
        size: 120,
        selected: selected,
        fallback: () => const Text('AS'),
      ),
    );
    await tester.pumpWidget(avatar(null));
    expect(find.text('AS'), findsOneWidget);
    await tester.pumpWidget(avatar(picked));
    expect(tester.widget<Image>(find.byType(Image)).image, same(picked));
    expect(find.text('AS'), findsNothing);
  });
}
