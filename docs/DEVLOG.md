# DEVLOG — Agoge

Mais recente no topo.

## 2026-12-11 — Notificações abrem a tela certa; pasta Bloqueados oculta
- **Notificações com destino**: cada lembrete leva a rota no payload, e `MainActivity.routeOf` lê o payload de `SELECT_NOTIFICATION` como rota, ao lado do `agoge_route` das telas nativas.
  - check-in → `/checkin/manha` e `/checkin/noite`;
  - Angelus/Regina Caeli → a oração aberta;
  - confissão → exame;
  - relatório do parceiro → parceiro;
  - fim do foco → `/foco`;
  - treino → `/treinos`.
- Os lembretes ligados são reagendados a cada abertura (check-in e Igreja), então os antigos ganham a rota sem o usuário mexer. O relatório do parceiro só ganha a rota quando for religado.
- **Bug**: o fim do foco usava o id 120, o mesmo do check-in da manhã, e um substituía o outro. Foi para 140.
- **Pasta Bloqueados** oculta na gaveta, porque ver os ícones já é gatilho. As regras continuam em Proteção → Apps; mover um app para "Bloqueados" o esconde da grade.
- No celular: o toque simulado (`SELECT_NOTIFICATION` + payload) abriu o check-in da manhã.

## 2026-12-11 — VPN em pausa com banco na tela (ADR-033)
- Fora da VPN, o Nubank ainda acusava a VPN de ter "características suspeitas", porque via a interface `tun0`. Agora a VPN pausa enquanto um banco está na tela e volta ao abrir qualquer outro app (`BankPause.kt` + `AgogeVpnService.onForeground`, chamado pela acessibilidade antes de decidir sobre o app).
- Conferido no celular:
  - Nubank aberto: VPN desligada;
  - tela inicial: VPN de volta, site adulto barrado;
  - do Nubank direto para o Chrome: VPN de volta antes do Chrome aparecer.
- Testes Kotlin: `BankPauseTest` (5).
- **Ajuste**: a pausa chegava cerca de 0,5 s depois de o Nubank abrir, e ele checa a VPN na abertura. Agora, quando o banco é aberto pela gaveta do Agoge, a VPN pausa **antes** (`pauseBeforeLaunch`), o app espera 600 ms o sistema desfazer a rede e só então abre o banco. Durante 4 s, eventos atrasados do próprio Agoge não religam a VPN. Aberto por notificação, o banco ainda pode pegar a VPN ligada.

## 2026-12-11 — Bancos fora da VPN (ADR-033)
- O Nubank não abria a conta com a VPN do Agoge ligada. Agora os bancos e carteiras conhecidos (`financeApps`) ficam fora da VPN (`addDisallowedApplication`) e não a enxergam.
- A lista vai no snapshot como `vpn.bypassApps`, é fixa e não contém navegador, o que um teste garante.
- Se a lista mudar com a VPN já ligada, ela é refeita na hora (`refreshBypass`). Ao abrir, o app regrava o snapshot uma vez, então os campos novos de uma atualização valem sem mexer em nada.
- Conferido no celular: as faixas de UID da VPN excluem o Nubank (10363) e mais dois bancos instalados; sites adultos continuam indo para o bloqueio do AdGuard.
- Celular (A54, Android 16): instalada a versão release com o ícone novo, por cima da antiga (mesma chave de assinatura). Acessibilidade, tela inicial e administrador ativos; VPN e bateria aguardando o usuário.

## 2026-12-11 — Ícone do app: espada em pé
- Ícone minimalista: espada em pé na cor de destaque (`#7DB9E8`) sobre o fundo do tema (`#0A0F14`).
- **Android 8+**: ícone adaptativo em vetor (`res/drawable/ic_launcher_foreground.xml` + `mipmap-anydpi-v26/ic_launcher.xml`), com `monochrome` para os ícones temáticos do Android 13+.
- **Android antigo e iOS**: PNGs gerados por `scripts/make_icon.py` (Python puro, sem dependências), redimensionados com `sips`. O PNG do iOS não tem canal alfa, como a App Store exige.
- Para mudar o desenho, altere os mesmos números no vetor e no script.

## 2026-12-11 — Teste completo: matriz de funcionalidades (etapa 7)
- `docs/TEST_MATRIX.md` lista cada função com o tipo de teste, onde ele está, o resultado e o que foi corrigido.
- Totais:
  - 299 testes Dart, `flutter analyze` limpo;
  - 34 Kotlin;
  - E2E 18/18 (cenários A–H);
  - build release ok.
- **Não testado**:
  - aparelho real (etapa 6): o A54 estava desconectado;
  - integração e capturas no emulador: o emulador travou na parte gráfica e depois num diálogo de falha;
  - UI da tela de bloqueio;
  - bateria sem restrições.
- **Pendências**:
  - rodar a etapa 6 no aparelho, conferindo antes a assinatura instalada (release × debug), porque `install -r` com chave diferente falha e não se desinstala;
  - ícone do app ainda é o padrão do Flutter;
  - fazer backup de `~/.agoge-keys`.

## 2026-12-11 — Varredura de interface: todas as rotas em tela pequena e fonte 130%
- **Teste de fumaça** (`test/features/route_smoke_test.dart`): abre 37 rotas (inclusive SOS, check-in, rotinas, proteção com noite protegida e aviso, Igreja offline e plano de treino) em 360×690, com fonte 1,0 e 1,3. Falha em qualquer estouro ou exceção, inclusive na abertura.
- **Achados e correções** (todos só com fonte 1,3):
  - **Tela inicial**, estouro de 157 px: a data ficava espremida pelo "Nv · XP" e virava uma coluna de quatro palavras. Agora a data e o nível ficam empilhados; o relógio grande não cresce com a fonte do sistema; o modo e "Todos os apps" ficam lado a lado (quebram linha se precisar); e o aviso do dock vazio ficou compacto.
  - **Proteção**: o botão de cada passo espremia o título; agora fica embaixo do texto.
  - **Terço**: "Voltar" e "Próxima" dividem a largura.
  - **Gerador de treino**: "Ajustar respostas" e "Salvar treino" dividem a largura.
- **Capturas no emulador**: não deu. O emulador travou na parte gráfica: `screencap` não respondia e o app ficava na tela de abertura do Android, sem erro do Flutter, mesmo sem Impeller. Reiniciei com renderização por software (ver próxima entrada).

## 2026-12-11 — Menos gatilhos de ansiedade: desbloqueios, notificações seguradas e canais calmos (ADR-032)
- **Desbloqueios por dia**: o serviço de acessibilidade conta `ACTION_USER_PRESENT` (registro dinâmico, porque esse broadcast não chega pelo manifesto). Guarda só o número por dia (`screen_unlocks_<dia>`, separado do "Preciso abrir"). Aparece em Uso de hoje e na revisão da semana, em texto neutro: "Média de 32 desbloqueios por dia nesta semana: menos checagens que na semana passada".
- **Notificações seguradas**: o filtro passa a segurar as notificações das distrações sempre que elas estão bloqueadas (Foco/Dormir, horário, noite protegida ou limite esgotado), não só no Foco. Uso de hoje mostra a contagem por app. Mensagens de pessoas (essenciais ou apps sem regra) nunca são seguradas.
  - **Diferença do plano**: não há "resumo em 2–3 horários". O Android não deixa reenviar a notificação original depois de cancelada, então o resumo é a contagem.
- **Revisão das notificações do Agoge**:
  - o lembrete do check-in usa um canal próprio, "Bem-estar", de baixa importância (sem som nem pop-up), e não mais o da Igreja;
  - o fim do foco deixou de usar importância alta (canal novo `foco_calmo`, porque o Android não muda a importância de um canal já criado);
  - os avisos de proteção desligada já eram silenciosos;
  - nada de "sequência em risco".
- **E2E**: cenário H (bloquear e desbloquear a tela conta 1). A falha intermitente era o F: os Ajustes a frio levaram 4,5 s para mostrar o texto, e a checagem parava em 6 s. Agora ela segue por até 15 s enquanto os Ajustes estão abertos, e o tique de 15 s também confere. 18/18 em duas execuções seguidas.
- Testes: resumo dos desbloqueios (domínio) e Uso de hoje com desbloqueios e notificações seguradas (widget).

## 2026-12-11 — Noite protegida e rotinas para acordar e dormir (ADR-031)
- **Noite protegida** (Proteção → "Noite protegida", opt-in, padrão 23:00–06:00):
  - é um bloco sintético "Noite protegida" (tipo dormir, bloqueio total) somado aos horários (`withNight`). Vai no snapshot como um horário comum, então o nativo não precisou de lógica nova;
  - só abrem os essenciais, os liberados e o Agoge;
  - a tela de bloqueio da noite oferece "Respirar com calma (SOS)" e "Oração da noite";
  - ligar e apertar são livres; desligar, encurtar ou deslocar pede autenticação (`nightLoosens`).
  É opt-in de propósito: um bloqueio total mal configurado já deixou alguém sem celular.
- **Rotinas** (`/rotina/manha`, `/rotina/noite`; Ajustes → Bem-estar e ícone no cartão do check-in):
  - lista de passos editável, com padrão (levantar sem celular, água, oração, check-in… / celular longe da cama, exame, respiração…);
  - atalhos para check-in, exame, terço, orações e SOS;
  - progresso só do dia, sem pontos.
- Testes: domínio da noite (madrugada, snapshot, afrouxar), widget (ligar sem autenticação, desligar barrado sem autenticação, WhatsApp essencial abre) e rotina (marcar, editar, persistir). 295 Dart e 34 Kotlin.
- **Não feito**: a "manhã sem tela" automática depois do despertador (o Android não informa quando a pessoa acordou). Dá para criar um horário de bloqueio de distrações das 6:00 às 6:45 em Horários. A escala de cinza na noite segue a opção existente (Foco/Dormir), que exige conceder a permissão por adb.

## 2026-12-11 — Ajustes de revisão: privacidade, apps novos, bateria e Foco de 30 min
- **Privacidade do backup**: os campos "preocupações" e "onde tropecei" do check-in saem em branco no backup (`BackupService.privateFields`). Restaurar no mesmo aparelho não apaga o texto local. A recuperação continua fora. A sync é só local hoje, e o contrato dela registra que uma sync futura não pode levar esses dados.
- **Apps novos**: só navegadores e distrações conhecidas ganham regra sozinhos. Outro app social ou de vídeo (poderia ser WhatsApp ou Meet) só mostra o aviso para revisar.
- **Bateria sem restrições**: passo novo em Proteção, pelo diálogo do sistema (as Informações do app do Agoge ficam fechadas pelo guarda). Sem isso, a Samsung mata os serviços.
- **Guarda**: inclui `com.android.vpndialogs` ("Desconectar" na notificação da VPN). O consentimento da VPN passa. 10 testes.
- **SOS**: o Foco agora vale 30 min e volta sozinho ao Normal, como no plano. O chip da tela inicial mostra "Modo Foco até 15:30". Fica em `LauncherState.modeUntil`, com o vencimento conferido a cada 30 s (`modeExpiryProvider`). Se o app não estiver vivo, o nativo segue em Foco até o Agoge voltar (lado seguro).
- 290 testes Dart e 34 Kotlin verdes.

## 2026-12-11 — Fechar brechas: Ajustes, sites das distrações e apps novos (ADR-030)
- **Ajustes do sistema** (`SettingsGuard.kt`, função pura com 8 testes): com a proteção ligada, o serviço fecha as telas que desligam o Agoge por fora. São elas: informações do app (forçar parada, limpar dados, desinstalar), acessibilidade do Agoge, VPN do Agoge e desativar administrador. Aparece "Para desligar a proteção, use o Agoge: Proteção → Desligar (espera de 15 min)". Os Ajustes de outros apps e a ativação do administrador continuam livres. Desligada a proteção pelo caminho certo, os Ajustes voltam a abrir.
- **Sites das distrações**:
  - o snapshot leva `vpn.distractionDomains`, os sites dos apps marcados como distração (YouTube → youtube.com, youtu.be; Instagram → instagram.com…);
  - a VPN os barra só quando as distrações estão bloqueadas (horário, Foco/Dormir ou limite diário esgotado; `PolicyEvaluator.distractionsBlockedNow`, estado em cache por 10 s);
  - um tempo combinado ativo libera.
- **Apps novos**:
  - navegador recém-instalado (lista ampliada) vira "Navegador";
  - rede social ou vídeo (categoria do Android 4 ou 2) vira "Distração";
  - aviso calmo na tela inicial ("App novo: …", toque para revisar).
  A lista conhecida fica em `protection_known_pkgs`; a primeira leitura só registra.
- **E2E no emulador**: 17/17. Cenários novos:
  - F: Ajustes do Agoge fechados, de outro app livres, livres com a proteção desligada;
  - G: instagram.com resolve dentro do limite e é barrado no Foco, outros sites seguem.
- **Achados no caminho**:
  - os Ajustes do Android 15 (Compose) carregam o texto segundos depois de abrir: o guarda confere a cada 1 s por até 6 s, mais uma checagem depois do "voltar", que o Android às vezes cancela durante a animação;
  - nos testes, um `Future` do `rootBundle` em cache vindo de outro teste nunca completava, e o `push` travava (agora `cache: false`);
  - o bootstrap lia o `ref` depois de `await` (agora captura antes).
- **Fica para o aparelho**: validar os textos dos Ajustes da Samsung (One UI), já cobertos pelos sinônimos em PT/EN. Modo seguro: o Android não roda serviços de terceiros nele, então não há o que fazer além do aviso de proteção desligada quando ela cai.

## 2026-12-11 — SOS, dias limpos e check-in da manhã e da noite (ADR-028/029)
- **SOS** (`/sos`, ícone de folha ao lado do relógio, cartão em Proteção, Ajustes → Bem-estar; a tela de bloqueio nativa já levava para cá). Serve para vontade de recair e para crise de ansiedade. São 5 passos no ritmo da pessoa:
  1. respiração 4/6 com círculo, sem cronômetro;
  2. aterramento 5-4-3-2-1;
  3. Ave-Maria e Salmo 23;
  4. ações (sair do quarto, água, banho frio…);
  5. "Venci" ou "Caí. Quero recomeçar agora", com uma frase acolhedora no fim.
  Atalhos: ligar o modo Foco e "Avisar alguém de confiança" (mensagem neutra pelo compartilhamento, com o nome do parceiro se houver).
- **Dias limpos**: opt-in em Ajustes. É privado: tabela `RecoveryEvents`, fora do backup, sem XP. Aparece numa linha discreta na tela inicial e no SOS, com o próximo marco (1, 3, 7, 14, 30, 60, 90, 180, 365). Desligar pede confirmação e apaga o histórico.
- **Check-in** (`/checkin/manha|noite`, tabela `DailyCheckins`):
  - **manhã** (até 12h): 3 prioridades, que viram tarefas importantes na área escolhida uma vez só, mais a intenção do dia;
  - **noite** (após 19h): o que deu certo, onde tropecei, gratidão, humor, energia e ansiedade de 1 a 5, e a caixa de preocupações, com link para o exame de consciência;
  - madrugada conta como o dia anterior;
  - cartão na tela inicial no horário certo;
  - lembretes opcionais às 7h30 e 21h, desligados por padrão;
  - a revisão da semana mostra as médias e a tendência da ansiedade, em texto neutro.
- **Drift v8**: `DailyCheckins` e `RecoveryEvents`. Migração testada (v7→v8); `daily_checkins` entra no backup.
- **Bug achado pelo teste**: o círculo de respiração estourava 24 px. A mensagem final do SOS passou para dentro da tela, porque o snackbar durante o `pop` gerava conflito de Hero.
- Funções puras: `features/recovery/domain/recovery.dart` (`cleanDays` em UTC, marcos) e `features/checkin/domain/checkin.dart` (janela, `checkinDay`, `summarize`). Repositório `WellbeingRepository`.
- **Pendente**: o Foco do SOS não volta sozinho depois de 30 min; o usuário troca o modo quando estiver bem. Decisão: menos surpresa.

## 2026-12-11 — Saúde da proteção
- Aviso calmo no topo da tela inicial (e em Hoje) quando falta algo, dizendo o quê ("Falta ligar: bloqueio de apps…"). Usa a cor de superfície do tema, sem vermelho. Voltar à tela inicial atualiza o status e o uso do dia.
- Notificação nativa (`ProtectionAlerts`, canal "Proteção", sem som) quando a acessibilidade, a VPN ou o administrador são desligados fora do Agoge. Ela leva direto a `/protecao`.
- Bug achado pelo teste: com o aviso, o meio da tela inicial estourava em telas baixas. O meio agora rola (`home-middle`), e puxar para cima no fim da lista abre a gaveta (`_OverscrollUp`, soma do arrasto como na gaveta).

## 2026-12-11 — Bloqueio que funciona: limite diário, reavaliação contínua, intenção ao abrir (ADR-027)
- **Diagnóstico do relato** ("no Descanso consigo usar Instagram e YouTube"):
  1. por desenho, o Descanso liberava as distrações e o Normal só pausava 10 s;
  2. o serviço só decidia em troca de janela, então nada acontecia com o app já aberto;
  3. no aparelho, depois da limpeza de dados de 10/12, não havia regras e a acessibilidade estava desligada.
- **Política (Dart e Kotlin)**: limite diário somado das distrações (`distractionBudget`, padrão 20). Normal e Descanso mostram a pausa com intenção e bloqueiam quando o limite acaba. Sete casos novos na fixture compartilhada.
- **Serviço**: tique de 15 s pela janela ativa, mais a reavaliação quando o snapshot muda. A tela apagada não conta como uso. A tela de bloqueio pega o foco de áudio. O processo é fechado até o Android 13; no 14+ o sistema não permite.
- **Tela de bloqueio**:
  - fluxo de intenção (para quê → quanto tempo → respiração 4/6 com círculo → abrir pelo tempo escolhido);
  - "Só passar o tempo" e "Estou ansioso" oferecem respiração, oração ou a rotina antes, e contam o impulso só como número;
  - "O tempo combinado acabou";
  - botões no tema glaciar; o limite e o conteúdo adulto levam ao SOS.
- **App**: predefinições aplicadas sozinhas na primeira vez (`protectionPresetsBootstrapProvider`); "Limite diário das distrações" em Proteção, onde aumentar pede autenticação.
- **E2E no emulador** (`scripts/e2e_block.sh`, API 35, receiver só de debug ampliado): Foco, Descanso, limite, horário começando com o app aberto e tempo combinado expirando, todos ok (11/11).
- **Achados no caminho**:
  - `GLOBAL_ACTION_HOME` antes da tela de bloqueio fazia o Android segurar a tela (removido);
  - logo após ligar, o serviço pode perder o primeiro evento (resolvido lendo a janela ativa no tique);
  - `pm clear` deixa o app "parado" e o serviço não liga (o script destrava com um broadcast).
- 273 testes Dart e 23 Kotlin verdes.

## 2026-12-11 — Gaveta: filtros só com ícone, pastas Compras/Finanças e pastas do usuário
- Filtros abaixo da busca só com ícone ("Todos" = grade; áreas com o ícone e a cor de cada uma). O nome aparece ao segurar (tooltip) e no leitor de tela. `AreaChip(iconOnly: true)`.
- Pastas automáticas novas: "Compras" (lojas e delivery: Mercado Livre, Amazon, Shopee, iFood...) e "Bancos e finanças" (Nubank, Itaú, Inter, PicPay, Carteira do Google...), por lista de pacotes conhecidos, já que o Android não tem categoria para isso.
- Pastas do usuário: "Mover para pasta..." → "Nova pasta..."; cada pasta tem um menu (⋮) para renomear ou excluir. Ao excluir, os apps voltam à pasta automática. Guardadas em `AppSettings` (`launcher_custom_folders`, `launcher_custom_assign`) e exibidas antes das automáticas. Escolher uma pasta fixa tira o app da pasta do usuário, e vice-versa.
- Teste: filtros sem texto, Compras/Finanças automáticas, criar → recarregar → renomear → excluir. 265 verdes.

## 2026-12-10 — Área Hobby e confirmação do bloqueio total
- Contexto: um bloqueio total mal configurado deixou o aparelho sem uso. Para sair, os dados do Agoge foram limpos (`pm clear`), a acessibilidade foi desligada e a tela inicial voltou para a do fabricante.
- Confirmação: salvar um horário "tudo bloqueado" que já está em vigor ou começa em até 10 minutos abre "Ativar bloqueio total?". O diálogo mostra quando começa e quando termina, o que continua abrindo (essenciais, liberados gerais e apps da área) e um alerta em vermelho quando não há nenhum app liberado. "Revisar" volta ao editor sem salvar. Vale também para o atalho "Expediente". Funções puras `spanLiveAt`/`spanStartsWithin` em `day_plan.dart`.
- Hobby: quinta área (`kAreaHobby`, cor âmbar, ícone de paleta), pasta própria na gaveta, hábito modelo "Tempo para o hobby" (3x/semana), atalho "Hobby: sáb e dom, 15h–17h" (tipo descanso, sem bloqueio) em Ajustes → Horários e hábitos, e opção nas boas-vindas. Schema v7: a migração só semeia as áreas (insert-or-ignore), preservando as escolhas existentes.
- Testes: migração v6→v7, confirmação (pede, "Revisar" não salva, confirmar salva; horário futuro salva direto), `spanStartsWithin`. 264 verdes.

## 2026-12-10 — Bloquear app por app; gaveta acompanha desinstalação
- Nova categoria "Sempre bloqueado" (ADR-025): Dart (`AppCategory.bloqueado`, `PolicyDecision.blockAlways`) e Kotlin (`BLOCK_ALWAYS`, tela "App bloqueado" só com "Voltar"). Três casos novos na fixture compartilhada (fora do foco, no foco, "Preciso abrir" não libera).
- Editor de regra compartilhado (`editAppRule` em `protection_apps_page.dart`): Livre ou uma categoria, cada uma com uma linha explicando o efeito, e orçamento para distração. Afrouxar "Sempre bloqueado"/"Adulto" pede autenticação. Disponível na tela Proteção → Bloquear apps e na gaveta (segurar o app → Bloqueio).
- Reinstalar: as regras são por pacote e nada as apaga. A tela de apps lista "Não instalados: a regra continua valendo se o app voltar".
- Bug: o app desinstalado continuava na grade, porque a lista de apps só era lida uma vez. Agora o `LauncherChannel` registra um receiver de `PACKAGE_ADDED/REMOVED/CHANGED/REPLACED` e avisa o Dart (`packagesChanged`). O `installedAppsProvider` recarrega e o ícone sai do cache. App desinstalado também some do dock (a escolha fica guardada).
- Teste: bloquear pela gaveta → desinstalar (sai da gaveta, regra listada como não instalada) → reinstalar (continua bloqueado). 257 testes Dart e 23 Kotlin verdes.

## 2026-12-10 — Ajustes: menu central de configurações e rotina
- Tela `/ajustes` (`lib/features/settings/settings_page.dart`) com seções Rotina, Áreas (ligar/desligar), Tela inicial (modo, apps e dock, definir como tela inicial), Proteção (status, apps, vídeos curtos, uso, horários de bloqueio), Treino (treinos, respostas, lembretes) e Dados (backup, créditos).
- `/ajustes/rotina`: horários do dia com área, "AGORA" e nível de bloqueio; tocar edita (o mesmo editor de `/protecao/horarios`, com a trava de horário em andamento extraída em `openBlockEditor`); botão "Completar com a rotina modelo"; hábitos com criar (nome, área, vezes por semana), remover e sugestões dos modelos.
- Acesso: ícone de ajustes ao lado do relógio na tela inicial, primeiro item do menu de segurar a tela, e ícone na AppBar do Perfil (um cartão na lista empurrava os lembretes e quebrava o teste do Perfil).
- Refatoração: `pickAppMode`/`modeIcon` públicos (tela inicial e ajustes usam o mesmo seletor) e `ScheduleBlockCard` público, com a área opcional.
- Correção: `RoutineRepository` e `WorkStudyRepository` agora recebem o `clockProvider`. O cartão novo de estudo usava a data real; com o relógio de teste no dia anterior, o teste "matéria, cartão e revisão" falhava a partir de 10/12.
- Revisão: o item Treinos usa `go` (é aba do shell). Desligar uma área não afrouxa bloqueio: blocos e snapshot não filtram por `enabled`.
- Testes: grupo "ajustes" (ícone da home abre os ajustes, desligar área, trocar modo; rotina com modelo, editar horário, criar/remover hábito, sugestão). 252 testes verdes.

## 2026-12-09 — VPN corrigida e horários de bloqueio
**VPN ("o navegador não funciona")**
- Causa principal: o release não declarava `INTERNET` (o template do Flutter só declara em debug/profile). Todo socket da VPN falhava com EPERM, nenhum DNS resolvia e o navegador parava. Nos testes anteriores, com build debug, funcionava. A liturgia online também falharia.
- Desempenho: consulta paralela aos dois AdGuard, Cloudflare como reserva em 700 ms, SERVFAIL em 2,5 s, cache de 2 min e pool de 32 (ADR-023). Medido do Mac: o AdGuard primário leva às vezes 1,5–2,8 s, e o secundário ~15 ms.
- Robustez: leitor do túnel com try por pacote, MTU 1500, VPN religa após atualização do app (`MY_PACKAGE_REPLACED`).
- No aparelho: depois da atualização a VPN voltou sozinha; 30 domínios resolvidos em paralelo sem falhas; site adulto → página de bloqueio do AdGuard.
- Testes Kotlin novos: SERVFAIL, chave de cache, troca de ID.

**Horários de bloqueio** (ADR-024)
- `DayBlocks` v6: `weekdays` e `lock` (migração testada v5→v6). Tela `/protecao/horarios`: lista com "AGORA" e o nível de cada horário; editor (nome, início/fim, dias, nível, área, tipo); atalho "Expediente 8h–12h e 14h–17h, seg a sex, tudo bloqueado"; lista "Liberados no bloqueio total".
- Política (Dart e Kotlin, 16 casos novos na fixture compartilhada): bloqueio total, liberados, navegador liberado ainda exige o filtro, adulto sempre bloqueado, "Preciso abrir", almoço livre, fim de semana, bloco que atravessa a meia-noite.
- Nativo: `BLOCK_SCHEDULE` com título e horário de fim na tela de bloqueio. Apps sem launcher passam. Essenciais fixos ampliados (teclado, câmera e relógio da Samsung, chamada, permissões).
- Gaveta: a busca não abre o teclado ao entrar (commit `2716636`).
- Revisão: o bloqueio vinha do bloco que começou por último. Com os blocos do modelo (sem bloqueio) sobrepostos a um "Trabalho 8h–18h, tudo", ele só valeria no almoço. Agora vale o bloqueio **mais forte** entre os blocos em vigor, com os liberados somados (Dart `strongestLock`, Kotlin `activeLock`). O modo continua vindo do bloco mais recente. Seis casos de sobreposição foram acrescentados à fixture, e a trava de edição cobre qualquer bloco em vigor.
- Pendências: validar um bloqueio total real no aparelho (digitar, câmera, Ajustes, alarme); decidir se afrouxar um horário exige a espera de 15 min; revalidar no aparelho o desligamento da VPN com a correção do EBADF (passa pela espera de 15 min).

## 2026-12-09 — Gaveta: deslizar para cima e grade de apps
- Tela inicial: `SwipeUpDetector` abre a gaveta com um gesto rápido (> 250 dp/s) ou com um arrasto lento de ~80 dp para cima. Antes só abria com um gesto rápido (> 300).
- A gaveta sobe de baixo (`CustomTransitionPage`: slide + fade, 240 ms). Puxar para baixo no topo da lista fecha a gaveta.
- Apps em grade de 4 colunas, com ícone e nome, dentro das pastas e na busca. App trancado aparece esmaecido, com um cadeado no canto.
- Bug evitado: um `GridView` dentro do `ExpansionTile` lia o estado da pasta (um bool) na mesma PageStorage e quebrava. A grade das pastas agora usa `Wrap`.
- Teste novo em `pivot_pages_test`: arrasto lento abre, puxar para baixo fecha, gesto rápido abre.
- No aparelho (A54): deslize lento (~89 dp em 1,5 s) e rápido abrem a gaveta. Puxar para baixo **não fechava**: o toque real chega em passos de poucos px, e a regra exigia mais de 12 px num único evento. Agora soma o excesso ao longo do arrasto (fecha a partir de 60 px). O teste passou a arrastar em passos pequenos: falha no código antigo e passa no novo. Revalidado no aparelho.

## 2026-12-09 — Visual: paleta fria e acabamento
- Novo tema "glaciar" (ADR-022) em `lib/theme/app_theme.dart`: paleta azul-noite, gelo e verde-água; tipografia com títulos leves; estilo único para cartões, botões, campos, chips, switches, folhas, diálogos, snackbars e barra de navegação.
- Tela inicial com relógio grande. Gaveta com ícone colorido para cada pasta. Cores das categorias da proteção alinhadas à nova paleta.
- Nativo: `res/values/colors.xml`. O fundo de inicialização deixou de ser branco (acabou o flash na abertura); tela de bloqueio, widgets e fallback usam a nova paleta.
- Conferido com capturas renderizadas em teste (Roboto real) e instalado no aparelho (release).

## 2026-12-09 — Pivô: VPN e Device Admin no aparelho; release assinado
- VPN DNS (Galaxy A54, Android 16, DNS privado em "automático"): google.com e wikipedia.org resolvem normal; pornhub.com/xvideos.com → 94.140.14.35 (página de bloqueio do AdGuard); doubleclick.net/googleadservices.com → 127.0.0.1. No Chrome, o site adulto não abre (ERR_SSL_PROTOCOL_ERROR). O AdGuard primário teve timeouts ocasionais e a reserva respondeu.
- **Bug corrigido**: ao parar a VPN, uma consulta pendente escrevia no túnel já fechado (EBADF) numa thread do pool sem catch e derrubava o processo inteiro (launcher e acessibilidade). A resposta agora é descartada quando o filtro está inativo e as falhas de escrita são registradas no log. A correção não foi revalidada no aparelho, porque o build release não tem o receiver de debug.
- Device Admin: com o admin ativo, `pm uninstall` falha com `DELETE_FAILED_DEVICE_POLICY_MANAGER`. Admin removido depois do teste.
- Release assinado com a chave própria (ADR-021). O APK de teste (debug) foi desinstalado para trocar de assinatura, e o release está instalado. Cold start do release: 420–550 ms (1ª vez 1054 ms; depois da reinstalação 799 ms).
- Aparelho restaurado: `ACTIVATE_VPN` de volta a `ignore`, sem VPN ativa, admin removido e acessibilidade original. O Agoge não foi definido como tela inicial.
- Pendências: espera de 15 min com mudança de hora; revalidar a parada da VPN com a correção; fazer backup de `~/.agoge-keys`.

## 2026-12-09 — Pivô: validação no aparelho físico (Galaxy A54, Android 16)
- Bloqueio (Chrome como distração em Foco): 1ª abertura com o serviço frio 1075 ms; depois 146–224 ms evento→tela (meta < 500 ms atingida).
- Shorts: YouTube 21.47.483 detectado e bloqueado (BACK) pelos ids `reel_*`.
- Reels: Instagram 458.0.0.58.163 (logado) — aba Reels detectada e bloqueada em menos de 1 s após abrir (log `video curto bloqueado em com.instagram.android`), com o detector `clips_viewer_view_pager` + texto "reels" e modo Bloquear. O log não diz qual dos dois sinais disparou.
- Cold start em build debug: 4,1 s (debug é JIT; medir com build release).
- Não testados por tempo: VPN DNS e Device Admin (validados antes no emulador), espera de 15 min com mudança de hora.
- Configurações do aparelho restauradas (serviços de acessibilidade originais; proteção desligada).

## 2026-12-09 — Pivô: validação no emulador e correções
**Validado (AVD `agoge_test`, Android 15, imagem 16k em host Intel)**
- Onboarding → home do launcher; Agoge como Home (`set-home-activity`); gaveta em pastas (Essenciais, Produtividade, Navegadores...).
- Bloqueio de ponta a ponta: snapshot com Chrome como distração + modo Foco → `BlockActivity` "Agora é hora de focar"; latência evento→tela 557–870 ms com o emulador sobrecarregado (carga 20–40). Medir no aparelho real (meta < 500 ms).
- Widgets "Agora" e "Igreja" registrados no `AppWidgetService`.
- Rota vinda do nativo (`agoge_route`) abre a tela pedida a frio e a quente.

**Corrigido**
- O extra `route` colidia com o extra de rota inicial do próprio Flutter (que em release passa a ser verificado/ignorado): renomeado para `agoge_route`.
- Rota pedida na abertura a frio era descartada pelo redirecionamento do boot: agora espera o `bootstrapProvider`.
- Pré-aquecer o engine na `Application` rodava Dart em todo início de processo (inclusive quando só os serviços sobem): trocado por engine criado na 1ª abertura e guardado no `FlutterEngineCache` (`provideFlutterEngine` + `shouldDestroyEngineWithHost=false`).
- Tela de emergência: espera 20 s e some sozinha quando o Flutter termina de carregar.
- "1 apps" → "1 app".

**Limites do ambiente**: a imagem do emulador derruba GMS/SystemUI/system_server (crash do GC do ART) e chegou a reiniciar o framework durante os testes; não deu para validar VPN, Shorts/Reels (sem YouTube/Instagram), admin nem cold start confiável. Pendente no aparelho físico.

## 2026-12-09 — Pivô: testes
**Feito**
- Fixture compartilhada `test/fixtures/block_policy_cases.json` (32 casos) rodando em Dart (`policy_fixture_test`) e em Kotlin (`PolicyEvaluatorTest`). Revelou divergências: o espelho Dart não tinha 7 essenciais fixos (câmera, teclado, instalador), e o avaliador Kotlin só tratava app suspeito (heurística adulta) fora dele; os dois foram alinhados.
- Kotlin: `FrictionStateTest`, `ShortFormEngineTest`, snapshot nulo/desligado/versão inválida (20 testes com o `DnsPacketTest`).
- Dart: calendário litúrgico (Páscoa/Advento conhecidos, cores, ciclos, jejum), terço, santo do dia, plano dos Evangelhos, Pomodoro, revisão espaçada, metas, revisão semanal, snapshot (ida e volta), pastas da gaveta, widgets, relatório do parceiro, parser da liturgia, repositórios (Igreja com `MockClient`, Trabalho/Estudos), `FocusController`, backup (ida e volta, tabelas válidas), migração v4→v5, e 16 testes de widget das telas novas. Total: 221 testes Dart.
- Bugs achados e corrigidos: menu do app na gaveta estourava a altura (agora rolável); texto de backup inválido mostrava a mensagem crua do parser.

## 2026-12-09 — Pivô: pendências implementadas
**Feito**
- Gaveta em pastas por categoria (`app_folders.dart`: escolha manual > regra de proteção > favorito de área > pacotes conhecidos > categoria do Android > Outros); "Mover para pasta" no menu; apps bloqueados esmaecidos com cadeado e motivo (`appDecisionProvider` usa `evaluatePolicy`).
- Widgets Android "Agora" e "Igreja" (`AgogeWidgets.kt`; o Dart grava os textos via `setWidgetData`).
- Parceiro de responsabilidade (`/protecao/parceiro`): relatório só com agregados e pedido de apoio por compartilhamento do sistema; botão "Avisar meu parceiro" ao pedir para desligar.
- Santo do dia embutido (`saints.dart`), Regina Caeli no Tempo Pascal (lembrete reagendado a cada abertura e atalho na Igreja).
- Aviso de fim de foco/pausa com o app em segundo plano (`ReminderService.scheduleOnce`).
- `FlutterEngine` pré-aquecido na `Application` e `FallbackHomeActivity` (lista nativa de apps) se o Flutter não sinalizar `markReady` em 10 s.

**Limites**: o fallback cobre tela em branco/travada, não um crash dentro do `onCreate` do `FlutterActivity`. O santo do dia é uma lista dos memoriais mais conhecidos, sem calendário diocesano.

## 2026-12-09 — Pivô: Fase 6 (acabamento)
**Feito**
- Revisão semanal (`/revisao`, serviço puro `buildWeeklyReview` + reflexão salva na captura rápida).
- Backup/restauração JSON por área de transferência (`/backup`), sem o estado de proteção.
- Plano "Evangelhos em 89 dias" na Igreja.
- Escala de cinza opcional em Foco/Dormir (canal nativo `setGrayscale`, exige `WRITE_SECURE_SETTINGS` via adb).
- Atalhos no Perfil (Revisão, Proteção, Backup); docs: ARCHITECTURE e ADR-019/020.
- Correção de migração: `tasks.project_id` não é adicionado de novo ao vir de v<3.

**Não feito (documentado)**: widgets Android, parceiro de responsabilidade, ajustes de acessibilidade (TalkBack/fonte 130%) e medição de cold start: ficam para a etapa de testes no aparelho.

**Próximo**: etapa final de testes (novos testes unitários/widget/Kotlin, casos compartilhados da política, validação no emulador 4 GB e no aparelho) e APK release.

## 2026-12-09 — Pivô: Fase 5 (Trabalho e Estudos)
**Feito**
- Drift v5: `Projects`, `Subjects`, `FocusSessions`, `Flashcards` e `Tasks.projectId`; `WorkStudyRepository` (projetos, matérias, sessões com XP único por sessão, cartões).
- Serviços puros: `pomodoro.dart`, `spaced_repetition.dart` (SM-2 simplificado), `weekly_goals.dart`.
- `FocusController`: Pomodoro 25/5/15 que liga o modo Foco (bloqueios) durante o foco e restaura o modo anterior nas pausas e ao parar.
- UI: `/trabalho` (meta semanal de foco, projetos e tarefas), `/estudos` (matérias com meta semanal), `/estudos/cartoes/:id` (revisão espaçada), `/foco`. Atalhos nos chips de área e no menu do launcher.

**Pendências**: testes (espaçamento, Pomodoro, metas semanais); notificação ao fim do foco com o app em segundo plano.

## 2026-12-09 — Pivô: Fase 4 (Igreja)
**Feito**
- Domínio puro: `liturgical_calendar.dart` (computus, tempo/cor litúrgica, ciclo A/B/C e I/II, título do dia, jejum/abstinência/preceito, mistérios do terço do dia) e `prayers.dart` (orações tradicionais, terço guiado, exame de consciência). Orações ficaram em Dart (const) e não em `assets/church/`, para não depender de carga de asset.
- Dados: Drift v4 (`ChurchNotes`, `LiturgyCache`); `ChurchRepository` (API `liturgia.up.railway.app/v2` com cache por data, pré-busca de 14 dias, notas de intenção/diário/paróquia); `Liturgy.parse` tolerante.
- `ReminderService` ganhou `scheduleAt`/`cancel` por id (Angelus 6/12/18h, confissão sáb. 9h) sem apagar os lembretes de treino.
- UI `/igreja` (+ `/liturgia`, `/oracoes`, `/terco`, `/exame`, `/notas/:kind`), hábitos espirituais sobre `Habits`, cor litúrgica na home.

**Pendências**: santo do dia embutido; Regina Caeli no Tempo Pascal no lugar do Angelus; testes (Páscoa/Advento conhecidos, parser da liturgia com fixture real).

## 2026-12-09 — Pivô: Fase 3 (proteção)
**Feito**
- Nativo (Kotlin): `AgogeAccessibilityService` + `BlockActivity` (distração com pausa/"Preciso abrir"; adulto sem desbloqueio), `PolicyEvaluator` (snapshot JSON versionado, essenciais fixos, circuit breaker, falha aberta), `ShortFormEngine` (Shorts/Reels por id de view + texto), `AgogeVpnService` (DNS local: AdGuard Family → Cloudflare Family + lista local), `AgogeAdminReceiver`, `NotificationFilterService`, `BootReceiver`, `FrictionState` (espera 15 min monotônica + frase), `ProtectionStore`, `ProtectionChannel`. `DnsPacket` com testes JVM.
- Dart: `ProtectionConfig` + `compileSnapshot`, espelho `evaluatePolicy`, `ProtectionService` (Android/Noop), `ProtectionNotifier` (cada mudança recompila e grava o snapshot; `protectionSyncProvider` reenvia ao mudar blocos/modo), rota nativa → Flutter (`launcherRouteRequestsProvider`).
- UI: `/protecao` (permissões com o porquê, avisos de serviço desligado e Private DNS estrito), `/protecao/apps` (categorias, presets, orçamento; afrouxar regra adulta exige autenticação), `/protecao/videos-curtos` (Bloquear/Limitar/Só em Foco + diagnóstico de ids), `/protecao/uso`, `/protecao/desligar`, `ProtectionBanner` na tela Hoje.
- Decisões: ADR-015..018.

**Pendências**: esmaecer/cadear apps bloqueados na gaveta; testes (casos compartilhados Dart+Kotlin, snapshot, fricção, ShortFormEngine) e validação no aparelho ficam para o fim, a pedido.

## 2026-12-09 — Pivô: Fase 2 (launcher Android)
**Feito**
- Manifest: `MainActivity` `singleTask` com filtro `HOME`+`DEFAULT`; `<queries>` `MAIN`+`LAUNCHER` (sem `QUERY_ALL_PACKAGES`). `LauncherChannel.kt` (listar apps, ícones PNG em cache LRU, abrir app, info do app, é launcher padrão?, abrir ajustes de app inicial, aviso de Home pressionado).
- Dart: `LauncherService` (`AndroidLauncherService` via MethodChannel; `NoopLauncherService` no iOS/testes), `LauncherStateNotifier` (dock de 4, favoritos por área, modo manual em `AppSettings`), `AppMode` (Normal/Foco/Descanso/Dormir; bloco atual força Foco/Dormir) e busca sem acento.
- UI: `/inicio` (PageView Rotina | Agora | Igreja, dock, modo, deslizar para cima = gaveta, segurar = menu), `/gaveta` (busca focada, chips por área, menu fixar/favoritar), `AppIcon`. Em Android o app abre em `/inicio`; nos demais, `/hoje`.
- Não feito: `FlutterEngine` em cache e activity de fallback nativo (risco anotado: se o Flutter falhar como HOME, o Android volta ao seletor de launcher).

**Pendências**: validar no aparelho (Home abre o Agoge, ícones, dock, cold start).

## 2026-12-09 — Pivô: Fase 1 (núcleo de rotina e design system)
**Feito**
- Schema v3 (Drift): `Areas` (ids determinísticos `area_<key>`), `Tasks`, `Habits`, `HabitLogs`, `DayBlocks`, `ActivityEvents`, `InboxItems`; migração v2→v3 preserva dados e semeia as 4 áreas.
- `ActivityRepository` (XP/nível/streak globais por evento, sem XP em dobro via `refId`) e `RoutineRepository` (áreas, tarefas, hábitos, blocos, caixa de entrada, modelos). `SessionRepository.finish` também grava o evento de treino.
- Domínio puro: `day_plan.dart` (bloco "Agora/Depois", virada de meia-noite, sequência de hábito), `routine_templates.dart`, `xpForTask/xpForHabit/routineMissions` em `gamification.dart`.
- Design system: cores/ícones por área em `AppTheme`, `SectionTitle`, `AreaChip`, `AgoraCard` (`lib/theme/components.dart`), `date_labels.dart`.
- UI: aba **Hoje** (`features/home/today_page.dart`: Agora, tarefas, caixa de entrada, hábitos, missões, áreas), captura rápida (`quick_capture.dart`), **Boas-vindas** (`onboarding/welcome_page.dart`: escolha de áreas; sem Treino o onboarding termina ali; com Treino segue para o questionário/gerador).
- Rotas: `/hoje` é a home; `/boas-vindas` é a porta de entrada (ADR-008 ajustado: só exige treino se a área Treino for escolhida).
- Testes: 103 passando (novos: repositório de rotina, migração, `day_plan`, tela Hoje).

**Pendências**: lembretes por área (feitos junto da Igreja, Fase 4); validação visual em emulador adiada (o AVD de 2 GB travou; usar o de 4 GB ou o aparelho).

## 2026-12-09 — Pivô para launcher: Fase 0 (base, ADRs e spikes de proteção)
**Feito**
- Checkpoint do estado anterior (commit `1278bcd`, 81 testes, `flutter analyze` limpo) e branch `pivo-launcher`.
- ADR-014 a ADR-018 (pivô, snapshot nativo de bloqueio, fricção, VPN DNS, privacidade); numeração duplicada 009/010 corrigida (ADR-012/013).
- Componentes nativos Android (Kotlin) já com forma definitiva, em `android/app/src/main/kotlin/br/com/agoge/agoge/`: `AgogeAccessibilityService`, `BlockActivity`, `AgogeVpnService`, `DnsPacket` (puro, testado), `AgogeAdminReceiver`, `ProtectionStore` (provisório: vira o snapshot do ADR-015 na Fase 3). `DebugControlReceiver` existe só no source set `debug` e comanda tudo por `adb shell am broadcast`.
- Testes Kotlin (`DnsPacketTest`, 6 casos: parse UDP/53, checksum IP, NXDOMAIN, subdomínios) rodam com `./gradlew :app:testDebugUnitTest`.

**Resultados dos spikes (emulador Pixel API 35 / Android 15, 2 GB)**
- **(a) VPN DNS — GO.** Só o DNS virtual (10.111.222.2/32) entra no túnel. Com a VPN: `example.com` resolve normal; `pornhub.com` e `xvideos.com` resolvem para `94.140.14.35` (IP de bloqueio do AdGuard Family); domínio da lista local volta NXDOMAIN. Sem a VPN (controle) os mesmos domínios resolvem para IPs reais. `doubleclick.net` voltou 127.0.0.1 (anúncio/rastreador bloqueado). Consentimento da VPN: em debug, `appops set <pkg> ACTIVATE_VPN allow` + `VpnService.prepare()` no app; em uso normal, o diálogo do sistema.
- **(b) Acessibilidade — GO (latência a medir no aparelho).** O serviço detecta o Chrome em primeiro plano e a `BlockActivity` cobre o app. Eventos chegaram ao serviço ~590–740 ms depois do `eventTime` no emulador de 2 GB (inclui a abertura fria do Chrome); a meta de < 500 ms precisa ser medida em aparelho real. `GLOBAL_ACTION_HOME` + `startActivity` em sequência perdia a corrida (a home vencia); a tela de bloqueio agora cobre o app e o "Voltar" leva à home.
- **(c) Device Admin — GO.** Com o admin ativo, `pm uninstall` falha com `DELETE_FAILED_DEVICE_POLICY_MANAGER`. `dpm remove-active-admin` não funciona para admin que não é de teste (por isso a ação `DEBUG_ADMIN_REMOVE`).
- **(d) "Configurações restritas"** (Android 13+): não se aplica a instalação por `adb`/`flutter run`; aplica-se a APK instalado manualmente. O onboarding da Fase 3 precisa guiar "Permitir configurações restritas" nas Informações do app.
- **Private DNS estrito**: com `private_dns_mode=hostname` o emulador não resolveu nada (sem DoT), então não houve prova de contorno; o sistema usa o provedor privado no lugar do DNS da VPN, por isso a Fase 3 deve ler `private_dns_mode`, avisar e tratar navegadores como bloqueados sem proteção ativa. Configuração do emulador restaurada.

**Pendências (precisam de você / do aparelho real)**
- O aparelho físico desconectou durante a sessão. Falta nele: latência real do bloqueio, YouTube/Instagram instalados (IDs de Shorts/Reels e versões), comportamento do Device Admin e da VPN na versão de Android dele.
- O emulador não tem YouTube/Instagram; Shorts/Reels só se validam no aparelho.

## 2026-11-16 — Pendências do plano: Perfil, builder, prontos, créditos, lembretes (passo 8)
**Feito**
- **Perfil** (`features/profile/`): nível com título (Recruta → Hoplita → Espartano → Rei), XP, sequência, respostas do questionário, "Editar respostas" (`/perfil/editar` = `OnboardingPage(editMode: true)`: mantém `onboarded=true`, salva e volta; sem isso o redirect jogava para o onboarding), lembretes e link para Créditos.
- **Créditos** (`/creditos`): atribuição CC-BY-SA (wger), free-exercise-db (Unlicense) e aviso de saúde (ADR-004).
- **Builder/edição de plano** (`features/workout_builder/plan_edit_page.dart`, `/plano/:id/editar`): renomear plano/dia, adicionar/remover dia, adicionar (busca), remover, reordenar e editar exercício (séries, reps, descanso, carga, notas). `PlanRepository`: `createEmpty`, `duplicate`, `rename`, `addDay/renameDay/removeDay`, `addExercise/updateExercise/removeExercise/moveExercise` (soft delete, posições recompactadas, `updatedAt` do plano atualizado). **Sem mudança de schema** (já havia `position`).
- **Treinos prontos na UI** + "Montar do zero" + "Duplicar e personalizar": FAB "Novo treino" com gerar / prontos / do zero. Importar um pronto não troca o plano ativo (só ativa se não houver nenhum).
- **Missões semanais** (`weeklyMissions`, puro): treinar 3x, 30 séries, 1 recorde; cartão na aba Treinos.
- **Vibração** ao fim do descanso (`HapticFeedback`); **imagens alternando** no detalhe do exercício (`AlternatingExerciseImage`).
- **Lembretes** (`data/notifications/reminder_service.dart`): `ReminderService` abstrato + `LocalReminderService` (flutter_local_notifications, agenda semanal nos dias de `reminderWeekdays(diasPorSemana)`; horário configurável no Perfil; configuração em `AppSettings` via `SettingsRepository`). Android: permissões, receivers, desugaring e `compileSdk` 37 em `build.gradle.kts`/manifest. Testes usam `FakeReminderService` (harness).
- **Duplicatas seed x wger**: validado contra a API real (961 inseridos, 12 vinculados). Dos 15 exercícios do seed sem vínculo, 7 tinham equivalente claro no wger; `nameEn` do seed ajustado para o nome do wger (supino reto, puxada, tríceps corda, testa EZ, mergulho no banco, stiff, mesa flexora) + teste de adoção. Os 8 restantes não têm equivalente seguro e continuam separados (ver Pendências).
- **`SyncService`** (`data/sync/`): contrato + `LocalOnlySyncService` (a implementação Firebase depende de config do projeto).
- **Validação em Android**: `flutter build apk --debug` OK (instalou o SDK Platform 37) e o app abre em emulador (onboarding renderizado). O emulador padrão de 2 GB matava o app por falta de memória (lmkd); com 4 GB roda.
- **Testes**: 64 -> 81 (`plan_edit_test`, `missions_reminders_test`, `profile_builder_test`, `alternating_image_test`, catálogo). `flutter analyze` limpo.

**Decisões** (ADR-009 a ADR-011).

**Não alterado de propósito**: sequência semanal usa a data local do aparelho (comportamento correto para "semana"); limitações seguem heurística por palavras-chave até haver tags por exercício; nomes em inglês do wger sem tradução pt continuam em inglês (sem tradução automática).

**Pendências (precisam de você)**
- Licenças Android: `flutter doctor --android-licenses` (interativo; o build já passou porque o Gradle aceitou a plataforma 37, mas o doctor segue avisando).
- iOS: instalar o runtime do simulador (Xcode > Settings > Components) e atualizar CocoaPods (`sudo gem install cocoapods` ou `brew upgrade cocoapods`). Lembretes no iOS não foram testados.
- Firebase/sync: criar projeto, `google-services.json` e `GoogleService-Info.plist`, e então implementar `SyncService`.
- Testar lembretes e vibração em aparelho real (emulador sem tela não valida).
- 8 exercícios do seed sem equivalente no wger podem aparecer duplicados com versões em inglês (flexão de braços, remada curvada, barra fixa, desenvolvimento com halteres, elevação lateral/frontal, rosca direta, afundo).

## 2026-11-13 — Biblioteca de exercícios e progresso (passo 7 do plano)
**Feito**
- **Biblioteca** (`features/exercise_library/`): busca sem acento, filtros por músculo e equipamento, miniatura (arquivo local ou URL, com ícone se faltar/erro), detalhe (`/exercicio/:id`: imagens, músculos, instruções e evolução pessoal) e criação de exercício personalizado (valida nome e duplicado).
- **Progresso** (`features/progress/`): `progress_stats.dart` (puro: volume, 1RM estimado, volume semanal, evolução por exercício, totais) e `ProgressPage` (totais, volume das últimas 8 semanas, conquistas bloqueadas/desbloqueadas, histórico). Streams novos em `SessionRepository` e providers (`finishedSetsProvider` etc.), que atualizam sozinhos ao concluir um treino.
- **Bugs achados pelos testes e corrigidos**: (1) `StreamBuilder` recriava o stream a cada build, causando laço infinito de rebuild na biblioteca; (2) os dois `FloatingActionButton` (Treinos e Exercícios) ficam montados juntos no `IndexedStack` e quebravam a transição de rota por tag de Hero duplicada (`heroTag: null`).
- **Testes**: 64 no total. Novos: estatísticas (4), biblioteca e progresso na tela (2). `test/support/harness.dart` centraliza a montagem do app; `act()` executa escritas no banco com a árvore montada.

**Notas de teste**: streams do Drift criados sob o relógio falso só avançam com `pump`; escritas no banco com a UI montada devem usar `act()` (um `runAsync` puro trava).

**Pendências**: aba Perfil (ainda provisória), editar plano/builder, notificações, Créditos (ADR-004), sync Firebase, templates prontos na UI, rodar em simulador/aparelho.

## 2026-11-13 — Execução do treino, gamificação e suíte de testes (passo 6 do plano)
**Feito**
- Commit do passo 5 (`e89d930`).
- **Gamificação pura** (`features/gamification/domain/gamification.dart`): XP por sessão (50 + 5/série + 25/recorde), nível (`100·(n-1)²`), sequência semanal (semanas consecutivas, início na segunda), recorde pessoal (1RM estimado Epley; peso corporal por reps; sem histórico não é recorde) e 7 conquistas.
- **`SessionRepository`**: `startOrResume`, `logSet` (corrige a mesma série em vez de duplicar, valida entrada, detecta recorde só contra sessões finalizadas), `undoSet`, `discard`, `lastPerformance` (pré-preenche carga/reps), `finish` (transação: XP, nível, sequência, conquistas; sem séries descarta e devolve `null`; não finaliza duas vezes). `PlanRepository.byId` e `dayItems`.
- **UI**: detalhe do plano (`/plano/:id`), execução (`/sessao/:planId/:dayId`: carga/reps por série, série extra, timer de descanso, descartar, resumo com XP/nível/recordes/conquistas) e cartão de nível/XP/sequência na aba Treinos.
- **Testes** (58 no total, `flutter test`): gamificação (17), repositório de sessões (12), fluxo de widget da sessão (2: concluir/desfazer/validar/finalizar; finalizar sem séries) além dos anteriores.

**Pendências / próximos passos**
- Rodar em simulador/aparelho (licenças Android, CocoaPods, simulador iOS).
- Biblioteca de exercícios, builder/edição de plano, progresso (gráficos/histórico), tela de conquistas, notificações, Créditos (ADR-004), sync Firebase, templates prontos na UI.
- Fuso: a sequência semanal usa a data local do aparelho.

## 2026-11-12 — Bootstrap, onboarding e gerador de treino (passo 5 do plano)
**Feito**
- Commits anteriores: fundação (`5018883`) e dados + catálogo (`50f2fdd`).
- **Bootstrap** (`lib/data/bootstrap.dart`, providers em `lib/data/providers.dart`): `bootstrapProvider` roda o seed (bloqueia a splash); sync wger, fallback de imagens e download para o aparelho rodam em segundo plano, cada etapa isolada (offline não derruba o app; tenta de novo na próxima abertura). `backgroundSyncEnabledProvider` permite desligar nos testes.
- **Roteamento** (`lib/router.dart` agora é `appRouterProvider`): `/splash` -> `/onboarding` (sem perfil concluído) -> `/gerador` -> `/treinos`. Redirect reage a `onboardedProvider`.
- **Onboarding** (`features/onboarding/`): objetivo, nível, dias/semana, tempo, equipamento, limitações. Salva o perfil com `onboarded=false`; só conclui ao salvar o primeiro treino. Reaproveita respostas se voltar.
- **Gerador** (`features/templates/domain/workout_generator.dart`, serviço puro): divisão por dias/nível (Full Body A/B/C, ABC, ABCD, ABCDE, PPL), nº de exercícios pelo tempo, séries/reps/descanso por objetivo e nível, filtro por equipamento e por limitações (palavras-chave), prioridade a exercícios curados e com imagem, determinístico (`variant` troca as escolhas).
- **Telas**: `GeneratorPage` (revisa, remove exercício, "Gerar outro", "Ajustar respostas", salva e ativa) e `WorkoutsPage` (lista planos, ativar/excluir). `PlanRepository.createFromGenerated`, `ProfileRepository.markOnboarded`, `SeedService.curatedNames`.
- Testes: 9 do gerador + 2 de widget (fluxo completo primeira abertura -> salvar; abrir direto em Treinos).

**Bug achado e corrigido**: `onboardedProvider` como `async*` com `yield*` nunca emitia (app preso na splash). Agora é um `Provider<AsyncValue<bool>>` derivado de `bootstrapProvider` + `profileProvider`.

**Notas de teste**: sqlite não avança no relógio falso do `testWidgets`. Os testes preparam o seed em `runAsync`, usam `_settle` (alterna espera real e `pump`), `closeStreamsSynchronously` e não chamam `db.close()` (trava dentro do relógio falso).

**Pendências / próximos passos**
- O app ainda não foi executado em dispositivo/simulador (licenças Android, CocoaPods e simulador iOS pendentes no `flutter doctor`); validado só por testes.
- Treinos prontos (templates em `assets/seed/templates.json`) ainda não aparecem na UI; `SeedService.importTemplate` existe.
- Limitações usam palavras-chave sobre nomes (heurística, não orientação médica); revisar quando houver tags por exercício.
- Não há detalhe do plano (ver/editar exercícios), builder, biblioteca de exercícios, execução do treino, progresso, gamificação, tela de Créditos.

## 2026-11-12 — Catálogo de exercícios: wger + free-exercise-db (passo 4 do plano)
**Feito** (`lib/data/exercise_catalog/`)
- `wger_mapper.dart`: converte `/exerciseinfo/` -> `CatalogExercise` (tradução pt > en, músculo latino -> grupo do app, equipamento, HTML -> texto, imagens com `is_main` primeiro).
- `wger_client.dart`: paginação via `next`, retry com backoff em 429/5xx/erro de rede, pausa entre páginas (rate limit).
- `exercise_catalog_sync.dart`: upsert por `wgerId`; adota exercícios do seed por nome PT ou EN (sem duplicar); não toca em personalizados; intervalo mínimo de 7 dias (`AppSettings.catalog_last_sync`); `force` ignora.
- `image_fallback_resolver.dart`: free-exercise-db; match por Jaccard de tokens >= 0,6 **e** mesmo grupo muscular; só preenche exercícios sem imagem.
- `exercise_image_store.dart`: baixa URLs para o diretório do app em lotes e troca por caminho local; falha mantém a URL.
- Schema v2 (migração): `Exercises.nameEn` e tabela `AppSettings` (chave/valor). Seed ganhou `nameEn`.
- Providers: `exerciseCatalogSyncProvider`, `imageFallbackResolverProvider`.
- 12 testes novos (mapper, client, sync, resolver, image store). Um deles pegou um bug de adoção do seed, já corrigido.

**Validação com APIs reais** (teste temporário, removido): 955 exercícios inseridos + 12 do seed vinculados, 0 ignorados; 11 grupos musculares populados; wger deu imagem a 282; o fallback preencheu +102; 598 ficam sem imagem (ícone do grupo).

**Decisões**: em atualizações o sync não altera nome nem grupo muscular de linhas existentes (planos e seed PT-BR dependem deles). Ver ADR-007.

**Pendências / próximos passos**
- Ninguém dispara ainda `sync()`, `fillMissingImages()` nem `downloadPending()`: falta o bootstrap no boot do app (em segundo plano, com o diretório de `path_provider`) e o seed no primeiro uso.
- 15 exercícios do seed não casaram com nenhum do wger e coexistem com equivalentes em inglês (possível duplicidade visual na biblioteca). Reduzir ajustando `nameEn` do seed ou ocultando duplicatas.
- Nomes de exercícios do wger sem tradução pt aparecem em inglês.
- Tela de Créditos (atribuição CC-BY-SA, ADR-004) ainda não existe.
- Pendências de ambiente (licenças Android, CocoaPods, simulador iOS).

## 2026-11-12 — Camada de dados: Drift, repositórios e seed (passo 3 do plano)
**Feito**
- Primeiro commit (fundação).
- Deps: drift, drift_flutter, path_provider, uuid; dev: drift_dev, build_runner. Gerar código: `dart run build_runner build --delete-conflicting-outputs` (~2,5 min na 1ª vez).
- Schema Drift (`lib/core/db/tables.dart`, `app_database.dart`, v1): Profiles, Exercises, WorkoutPlans, PlanDays, PlanExercises, WorkoutSessions, SessionSets, GamificationStates, UnlockedAchievements. Todas via mixin `SyncColumns` (UUID `id`, `updatedAt`, `deletedAt`). FKs ligadas (`PRAGMA foreign_keys = ON`).
- Repositórios (`lib/data/repositories/`): Exercise (busca sem acento + filtros, custom, soft delete), Plan (dias, exercícios, plano ativo único, soft delete), Profile (upsert de linha única). Providers Riverpod em `lib/data/providers.dart`.
- Seed (`assets/seed/`): 27 exercícios base e 3 templates (Full Body 3x, ABC, PPL). `SeedService` é idempotente e importa template -> plano.
- `lib/core/text_utils.dart`: `normalizeText`.
- 6 testes de dados com banco em memória; `analyze` e `test` limpos.

**Decisões**
- Exercícios do seed são identificados por nome normalizado (sem coluna de key), para o catálogo wger poder mesclar depois sem duplicar.
- Listas (equipamento, imagens, músculos secundários) guardadas como JSON em texto na v1.

**Pendências / próximos passos**
- Ninguém chama `seedExercises()` ainda: falta inicialização no boot do app (e checagem de onboarding no router).
- Sem `GamificationRepo` nem `SessionRepo` (virão com a execução de treino e a gamificação).
- Passo 4: `ExerciseCatalogSync` (wger) + `ImageFallbackResolver`.
- Depois: onboarding + gerador, biblioteca, builder, sessão, progresso.
- Pendências de ambiente (licenças Android, CocoaPods, simulador iOS) continuam abertas.

## 2026-11-12 — Build destravado + fundação (passo 2 do plano)
**Feito**
- Causa dos erros de `analyze`/`test`: `~/.pub-cache` (e o SDK) com dono `root` e permissão 700, herdado da instalação como root. Corrigido com `sudo chown -R $(whoami) ~/.pub-cache <flutter sdk>`.
- Mantido `package:material_ui` (Flutter 3.50 deprecou `material.dart`). Delegates de l10n via `GlobalMaterialLocalizations.delegates`.
- Dependências: flutter_riverpod, go_router, intl, flutter_localizations.
- `lib/main.dart` (ProviderScope), `lib/app.dart` (MaterialApp.router, locale pt-BR, tema escuro), `lib/theme/app_theme.dart` (preto/bronze/vermelho), `lib/router.dart` (StatefulShellRoute com 4 abas: Treinos, Exercícios, Progresso, Perfil), `lib/features/home/app_shell.dart`, `lib/features/placeholder_page.dart`.
- Pastas das features criadas (com `.gitkeep`). Teste de navegação entre abas.
- `flutter analyze` e `flutter test` limpos.

**Pendências / próximos passos**
- Primeiro commit (repo ainda sem commits).
- `flutter doctor`: aceitar licenças Android (`flutter doctor --android-licenses`), atualizar CocoaPods, instalar simulador iOS.
- Passo 3: Drift (schema, repositórios, seed de treinos prontos) e `ExerciseCatalogSync`.

## 2026-11-11 — Flutter instalado e projeto criado
**Feito**
- Flutter 3.50.0 (Dart 3.14.0) instalado via `git clone -b stable` em `~/development/flutter` (brew recusou rodar como root). Adicionar `~/development/flutter/bin` ao PATH.
- `flutter create --org br.com.agoge --project-name agoge --platforms android,ios .`

**Próximos passos**: passo 2 do plano (tema, rotas, esqueleto de features, l10n PT-BR). Rodar `flutter doctor` para checar Android SDK/CocoaPods.

## 2026-11-11 — Planejamento e setup inicial
**Feito**
- Criado o repositório git (branch `main`).
- Criados `CLAUDE.md`, `docs/DEVLOG.md`, `docs/ARCHITECTURE.md`, `docs/DECISIONS.md`.
- Planejamento completo do app registrado (ver ARCHITECTURE e DECISIONS).

**Decisões já tomadas** (detalhes em DECISIONS.md)
- Flutter + Riverpod + go_router + Drift; Material 3, tema escuro espartano.
- Catálogo de exercícios: wger API (principal) + free-exercise-db (fallback de imagens).
- Dados locais primeiro; Firebase (Auth + Firestore) em fase posterior via `SyncService`.
- UI em PT-BR.

**Pendências / próximos passos**
1. Instalar Flutter SDK (não instalado no Mac) e rodar `flutter create --org br.com.agoge --project-name agoge .`
2. Tema, rotas, esqueleto de features, l10n PT-BR.
3. Schema Drift + repositórios + seed de treinos prontos.
4. `ExerciseCatalogSync` (wger) + `ImageFallbackResolver`.
5. Onboarding + gerador, builder, biblioteca, sessão, progresso.
6. Gamificação (serviço puro), notificações, testes.
