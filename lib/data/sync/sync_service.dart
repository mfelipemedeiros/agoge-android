/// Contrato de sincronização na nuvem (ADR-003). Hoje só existe a versão
/// local (sem rede); a implementação com Firebase entra quando houver projeto
/// configurado (google-services.json / GoogleService-Info.plist).
///
/// Todas as tabelas já têm `id` UUID, `updatedAt` e `deletedAt`, o que permite
/// sync incremental com "última escrita vence" por linha.
///
/// Privacidade (ADR-028/029): uma sync futura NÃO deve levar `recovery_events`
/// nem os campos de `BackupService.privateFields` (preocupações e tropeços).
abstract class SyncService {
  /// `true` se há um backend configurado.
  bool get isEnabled;

  /// Envia e recebe alterações. Não faz nada quando [isEnabled] é `false`.
  Future<void> syncNow();
}

/// Padrão atual: tudo fica no aparelho.
class LocalOnlySyncService implements SyncService {
  const LocalOnlySyncService();

  @override
  bool get isEnabled => false;

  @override
  Future<void> syncNow() async {}
}
