import 'package:material_ui/material_ui.dart';

import 'package:data7_expedicao/domain/models/situation/situation_model.dart';
import 'package:data7_expedicao/domain/models/user_system_models.dart';
import 'package:data7_expedicao/ui/widgets/user_profile/widgets/permission_card.dart';

class ProfileAccess {
  ProfileAccess(this.systemData);

  final UserSystemModel? systemData;

  int get linkedSectors => [
    systemData?.nomeSetorEstoque,
    systemData?.nomeSetorConferencia,
    systemData?.nomeSetorArmazenagem,
  ].whereType<String>().length;
  int get granted => permissions.where((item) => item.hasPermission).length;
  late final List<PermissionData> permissions = _permissions(systemData);

  static List<PermissionData> _permissions(UserSystemModel? systemData) {
    if (systemData == null) return const [];
    return [
      PermissionData(
        title: 'Separar Fora da Sequência',
        description: 'Permite executar separações sem seguir a ordem padrão',
        icon: Icons.inventory_2,
        hasPermission: systemData.permiteSepararForaSequencia == Situation.ativo,
      ),
      PermissionData(
        title: 'Visualizar Todas as Separações',
        description: 'Permite visualizar separações além da fila operacional',
        icon: Icons.visibility,
        hasPermission: systemData.visualizaTodasSeparacoes == Situation.ativo,
      ),
      PermissionData(
        title: 'Conferir Fora da Sequência',
        description: 'Permite realizar conferências sem seguir a ordem padrão',
        icon: Icons.checklist,
        hasPermission: systemData.permiteConferirForaSequencia == Situation.ativo,
      ),
      PermissionData(
        title: 'Visualizar Todas as Conferências',
        description: 'Permite acompanhar todas as conferências disponíveis',
        icon: Icons.fact_check_outlined,
        hasPermission: systemData.visualizaTodasConferencias == Situation.ativo,
      ),
      PermissionData(
        title: 'Armazenar Fora da Sequência',
        description: 'Permite armazenar itens sem seguir a ordem operacional',
        icon: Icons.warehouse,
        hasPermission: systemData.permiteArmazenarForaSequencia == Situation.ativo,
      ),
      PermissionData(
        title: 'Visualizar Todas as Armazenagens',
        description: 'Permite visualizar armazenagens além da fila padrão',
        icon: Icons.inventory_outlined,
        hasPermission: systemData.visualizaTodasArmazenagem == Situation.ativo,
      ),
      PermissionData(
        title: 'Editar Carrinhos de Outros',
        description: 'Permite editar carrinhos vinculados a outros usuários',
        icon: Icons.shopping_cart,
        hasPermission: systemData.editaCarrinhoOutroUsuario == Situation.ativo,
      ),
      PermissionData(
        title: 'Salvar Carrinhos de Outros',
        description: 'Permite concluir o salvamento de carrinhos de terceiros',
        icon: Icons.save_outlined,
        hasPermission: systemData.salvaCarrinhoOutroUsuario == Situation.ativo,
      ),
      PermissionData(
        title: 'Excluir Carrinhos de Outros',
        description: 'Permite excluir carrinhos vinculados a outros usuários',
        icon: Icons.delete_outline,
        hasPermission: systemData.excluiCarrinhoOutroUsuario == Situation.ativo,
      ),
      PermissionData(
        title: 'Escaneamento de Prateleira',
        description: 'Obrigar escaneamento de prateleira na expedição',
        icon: Icons.qr_code_scanner,
        hasPermission: systemData.expedicaoObrigaEscanearPrateleira == Situation.ativo,
      ),
      PermissionData(
        title: 'Entrega em Balcão Pré-venda',
        description: 'Permite operação de entrega em balcão para pré-venda',
        icon: Icons.storefront_outlined,
        hasPermission: systemData.expedicaoEntregaBalcaoPreVenda == Situation.ativo,
      ),
    ];
  }
}
