# Agoge

**Launcher Android de foco, rotina e proteção contra o uso compulsivo do celular.** Interface em português do Brasil.

O Agoge substitui a tela inicial do celular. Ele junta o que ajuda a viver o dia com intenção (treino, trabalho, estudos, oração) e um bloqueio de apps e sites pensado para quem sofre com rolagem compulsiva, pornografia e ansiedade. O tom é calmo de propósito: sem alarmes, sem culpa e sem placar de falhas.

> **Aviso.** O Agoge é uma ferramenta de apoio, não é tratamento médico nem psicológico. Se você está em sofrimento, procure ajuda profissional. No Brasil, o CVV atende pelo **188** (24 h, gratuito) e o SAMU pelo **192**.

## O que ele faz

**Proteção** (só Android)
- Bloqueio de apps por modo (Normal, Foco, Descanso, Dormir), por horário e por **limite diário** somado das distrações. Ao abrir uma distração, o app pergunta a intenção, propõe uma respiração e concede um tempo combinado. Passado o tempo, o app sai da tela.
- Filtro de sites por **DNS** (uma VPN local que só trata consultas DNS) com bloqueio de conteúdo adulto e anúncios. Navegadores ficam barrados se o filtro cair.
- Vídeos curtos (Reels, Shorts) com limite próprio.
- **Noite protegida** (opcional), apps liberados por área e por bloco do dia.
- Desligar a proteção exige espera de 15 minutos mais uma frase, de propósito. Os Ajustes do sistema que desligariam a proteção são fechados enquanto ela está ligada.
- Parceiro de responsabilidade: um relatório semanal que você mesmo envia.
- Os bancos ficam fora da VPN (alguns recusam abrir com VPN ligada).

**Bem-estar**
- **SOS** para o impulso e para a crise de ansiedade: respiração, aterramento 5-4-3-2-1, oração, uma ação concreta e aviso ao parceiro.
- Contador privado de dias limpos (opcional, sem placar).
- Check-in da manhã e da noite, com humor, energia, ansiedade e uma caixa de preocupações. Esses textos ficam só no aparelho.
- Rotinas para acordar e para dormir.

**Rotina**
- Tela inicial com o "agora" do dia, hábitos, tarefas e áreas.
- **Treino**: gerador de treino, sessões, progresso e catálogo de exercícios.
- **Trabalho** e **Estudos**: projetos, tarefas, Pomodoro, cartões de revisão espaçada.
- **Igreja** (católica): liturgia do dia, Angelus, terço guiado, exame de consciência, intenções.

## Privacidade

- **Os dados ficam no aparelho** (SQLite). Não há conta, nem analytics, nem anúncios.
- O backup é opcional, copiado por você pela área de transferência. A lista de apps bloqueados, o uso, os textos íntimos do check-in e o contador de dias limpos **não entram no backup**.
- Rede, só para isto:
  - os **nomes de domínio** que seu aparelho consulta passam pelo DNS familiar da AdGuard (reserva: Cloudflare Family) quando o filtro está ligado. O conteúdo do tráfego não passa pelo Agoge;
  - liturgia do dia (API pública), imagens de exercícios (wger e free-exercise-db).
- Permissões sensíveis (acessibilidade, VPN, administrador do aparelho, notificações) são usadas **só** para o bloqueio. O código está aqui para você conferir.

## Como compilar

Requisitos: Flutter estável (Dart 3.14 ou mais novo) e Android SDK.

```sh
flutter pub get
flutter analyze && flutter test
flutter run                     # aparelho ou emulador Android
flutter build apk --debug    # gera o gradlew na primeira vez
cd android && ./gradlew :app:testDebugUnitTest --rerun   # testes Kotlin
```

- Sem `android/key.properties`, o build de release é assinado com a chave de debug. Para publicar, crie sua própria chave e o arquivo `key.properties` (fora do git).
- Para ser a tela inicial, o Agoge precisa de **acessibilidade**, **VPN** e **administrador do aparelho** ligados na tela Proteção.
- O teste de ponta a ponta do bloqueio (`scripts/e2e_block.sh`) roda num emulador Android com o app em modo debug.

## Documentação

- [Arquitetura](docs/ARCHITECTURE.md)
- [Decisões (ADRs)](docs/DECISIONS.md)
- [Diário de desenvolvimento](docs/DEVLOG.md)
- [Matriz de testes](docs/TEST_MATRIX.md), com o que foi e o que **não** foi testado

## Limites honestos

- O Android 14 ou mais novo **não deixa um app encerrar outro**. O bloqueio cobre o app com uma tela própria e tira o áudio, mas o processo pode seguir em segundo plano.
- A proteção funciona por atrito, não por força: quem tem acesso físico e determinação consegue desligá-la (por `adb`, por exemplo). A espera de 15 minutos e o parceiro existem para dar tempo ao impulso passar.
- O bloqueio foi validado em poucos aparelhos. Os textos dos Ajustes variam por fabricante, e relatos de outros aparelhos ajudam muito.

## English (summary)

Agoge is an Android launcher (Flutter + Kotlin, UI in Brazilian Portuguese) that combines a daily routine (workout, work, study, Catholic prayer) with an app/site blocker for people struggling with compulsive phone use, pornography and anxiety. It uses an accessibility service to block apps, a local DNS-only VPN to filter sites, and a device-admin policy to make disabling protection slow on purpose. Data stays on the device. Licensed under GPL-3.0.

## Contribuir e licença

Veja [CONTRIBUTING.md](CONTRIBUTING.md). Licença **GPL-3.0-or-later** (arquivo [LICENSE](LICENSE)). Créditos de conteúdo de terceiros em [NOTICE.md](NOTICE.md).
