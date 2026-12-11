# Como contribuir

Obrigado por querer ajudar. O Agoge é usado por pessoas em momentos frágeis, então o cuidado com o tom e com a privacidade vale tanto quanto o código.

## Princípios do produto
- **Calmo e previsível**: sem vermelho piscando, sem contagem regressiva grande, sem texto de culpa, sem placar de falhas.
- **Poucas notificações**, silenciosas e opcionais.
- **Privacidade primeiro**: nada de analytics, nada de enviar dados do aparelho. Dados íntimos ficam fora de backup e de sync.
- **Regulação em vez de só negar**: onde der, ofereça respiração, oração ou uma ação concreta.

## Fluxo
1. Leia `docs/ARCHITECTURE.md` e `docs/DECISIONS.md`.
2. Faça a mudança com testes. A lógica de negócio vai em serviços puros e testáveis.
3. Rode `flutter analyze` e `flutter test`. Para o código Android: `cd android && ./gradlew :app:testDebugUnitTest --rerun`.
4. Registre decisões novas em `docs/DECISIONS.md` e uma entrada no topo de `docs/DEVLOG.md`.
5. Abra o pull request descrevendo o que mudou e **em que aparelho e versão do Android você testou**.

## Convenções
- Estado com Riverpod, navegação com go_router, banco com Drift. Estrutura por feature (`lib/features/*`).
- Toda tabela tem `id` UUID, `updatedAt` e `deletedAt`.
- Textos da interface em português do Brasil.
- Não rode `dart format` no projeto inteiro (muda muitos arquivos de uma vez).

## Segurança
Se achar uma falha que permita burlar a proteção sem esforço, ou que vaze dados, avise em particular pelo recurso de aviso de segurança do repositório (Security → Report a vulnerability) antes de abrir uma issue pública.
