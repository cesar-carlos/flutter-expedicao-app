import 'dart:io';

import 'package:data7_expedicao/domain/models/user/system_qrcode_data.dart';
import 'package:data7_expedicao/domain/models/user/user_models.dart';

abstract class UserRepository {
  Future<CreateUserResponse> createUser({
    required String nome,
    required String senha,
    File? profileImage,
    int? codUsuario,
  });

  Future<LoginResponse> login(String nome, String senha);

  Future<AppUserConsultation> getAppUser(int codLoginApp);

  Future<AppUserConsultation> putAppUser(AppUser appUser, {bool linkOperator = false});

  Future<bool> validateCurrentPassword({required String nome, required String currentPassword});

  Future<bool> changePassword({required String nome, required String currentPassword, required String newPassword});
}

abstract interface class IQRCodeLoginRepository {
  Future<LoginResponse> loginViaQRCode(SystemQRCodeData qr, {required bool Function() isCurrent});
}
