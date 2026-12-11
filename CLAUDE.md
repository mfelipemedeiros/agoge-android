# CLAUDE.md — Agoge

Launcher Android de foco e proteção (Flutter + Kotlin), com áreas Treino, Trabalho, Estudos e Igreja, interface em PT-BR. Treino também roda no iOS; o bloqueio é só Android.

## Antes de trabalhar
Leia, nesta ordem:
1. `docs/ARCHITECTURE.md` — arquitetura, modelo de dados, convenções
2. `docs/DECISIONS.md` — decisões (ADRs) e o porquê
3. `docs/DEVLOG.md` — o que foi feito e próximos passos (mais recente no topo)

## Ao terminar cada etapa/commit
- Adicione uma entrada no topo de `docs/DEVLOG.md` (data, o que foi feito, arquivos principais, decisões, pendências).
- Atualize `docs/ARCHITECTURE.md` se a estrutura ou o modelo de dados mudou.
- Registre novas decisões em `docs/DECISIONS.md`.

## Convenções
- Estado: Riverpod. Navegação: go_router. Persistência: Drift (SQLite).
- Estrutura feature-first (`lib/features/*`, `lib/data/*`, `lib/core/*`).
- Todas as tabelas: ID UUID + `updatedAt` + `deletedAt` (preparo para sync).
- Lógica de negócio (gerador de treino, XP/streak/conquistas) como serviços puros e testáveis.
- Textos de UI em PT-BR.
- Antes de concluir: `flutter analyze` e `flutter test` limpos.
