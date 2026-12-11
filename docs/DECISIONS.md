# DECISIONS — Agoge (ADRs curtos)

## ADR-001 — Riverpod + go_router
Estado com Riverpod (testável, sem BuildContext); navegação declarativa com go_router.

## ADR-002 — Drift (SQLite) para persistência local
Relacional, com migrações e queries tipadas; adequado para histórico de treinos e para sincronizar depois. Local é a fonte da verdade offline.

## ADR-003 — Firebase local → nuvem
v1 100% local. Fase posterior: Firebase Auth (Google/Apple) + Cloud Firestore via `SyncService` abstrato (stub agora, `FirestoreSyncService` depois). Todas as tabelas com UUID, `updatedAt`, `deletedAt` para merge. Regras de segurança por `uid`; migração dos dados locais no primeiro login.

## ADR-004 — Catálogo de exercícios: wger + free-exercise-db
wger API (`/api/v2/exerciseinfo/`, `language=pt` com fallback `en`) é a fonte principal; catálogo gravado no Drift e imagens baixadas para o aparelho (offline total); re-sync semanal. free-exercise-db (`yuhonas/free-exercise-db`) preenche imagens ausentes (match por nome normalizado/músculo); sem match → ícone do grupo muscular. Tela de Créditos com atribuição CC-BY-SA. Respeitar rate limit (paginação, download em segundo plano).

## ADR-005 — Tema e idioma
Material 3, tema escuro "espartano" (preto/bronze/vermelho; paleta substituída pelo ADR-022). Interface em PT-BR; nomes/grupos traduzidos, instruções podem ficar em inglês na v1.

## ADR-006 — Exercícios do seed sem chave própria; match por nome normalizado
O seed e o catálogo wger convergem pelo `nameNormalized`, evitando duplicatas ao sincronizar. Listas simples (equipamento, imagens) são JSON em texto na v1; normalizar em tabelas só se surgir necessidade de consulta.

## ADR-007 — Sync do catálogo não sobrescreve nome/grupo de exercícios existentes
Após o vínculo com o wger (`wgerId`), o sync atualiza só `nameEn`, músculos secundários e instruções (e imagens se ainda não houver). Nome e grupo muscular ficam estáveis: os planos do usuário e o seed em PT-BR dependem deles. Imagens aceitas do fallback exigem nome parecido (Jaccard >= 0,6) e mesmo grupo muscular; é melhor mostrar o ícone do grupo do que uma imagem errada.

## ADR-008 — Onboarding só conclui ao salvar o primeiro treino
O questionário grava o perfil com `onboarded=false` e o gerador marca `true` ao salvar o plano. Evita estado "onboarded sem treino" e permite voltar e ajustar respostas durante a configuração. O redirect libera `/onboarding` e `/gerador` enquanto não concluído.

## ADR-009 — Gerador determinístico com `variant`
Mesmo perfil + mesma variante = mesmo treino (testável). "Gerar outro" incrementa a variante. Prioridade de escolha: exercícios curados do seed > com imagem > ordem alfabética, com rodízio por dia/variante. Limitações físicas filtram por palavras-chave no nome (pt/en); é uma heurística de conforto, não recomendação médica (a UI avisa).

## ADR-010 — Gamificação como funções puras; XP e conquistas calculados ao finalizar
Regras em `gamification.dart` (sem I/O); `SessionRepository.finish` aplica tudo numa transação, então XP/streak/conquistas nunca ficam inconsistentes com a sessão. Recorde considera apenas sessões finalizadas (descartadas e a própria sessão não contam), e sem histórico não há recorde, para não premiar a primeira vez. Só existe uma sessão aberta por vez.

## ADR-012 — Edição de plano sem mudança de schema; remoções são soft delete
O builder reutiliza `PlanDays`/`PlanExercises` (que já tinham `position`). Remover dia/exercício faz soft delete e recompacta posições, para que sessões antigas (que apontam para o dia) continuem válidas. Toda escrita atualiza `updatedAt` da linha e do plano (preparo para sync). "Duplicar e personalizar" copia o plano com `templateKey='custom'` e não o ativa.

## ADR-013 — Lembretes locais atrás de `ReminderService`
Notificações locais semanais (sem servidor) via flutter_local_notifications, agendamento inexato (sem permissão de alarme exato). Dias derivados de `daysPerWeek` (`reminderWeekdays`), horário padrão 18:00, estado em `AppSettings`. A permissão é pedida só ao ligar. O serviço é abstrato e trocado por fake nos testes porque canais de plugin não existem em `flutter test`.

## ADR-011 — Adoção de exercícios do seed pelo nome em inglês do wger
O vínculo seed↔wger é por `nameEn` normalizado. Só se ajusta o `nameEn` do seed quando há equivalente claro no wger; sem equivalente seguro, prefere-se manter duplicado a vincular o exercício errado (instruções/imagens trocadas). Não há tradução automática de nomes.

> Nota (2026-12-09): ADR-009/010 apareciam duas vezes; as segundas ocorrências foram renumeradas para ADR-012 (edição de plano) e ADR-013 (lembretes).

## ADR-014 — Pivô: Agoge vira launcher de produtividade e rotina (Android primeiro)
O app passa de "treino" para launcher pessoal com áreas Treino, Trabalho, Estudos e Igreja (católica). Treino permanece como área intacta. Android é o alvo: o app vira app HOME e carrega a proteção (bloqueio de distrações e pornografia, Shorts/Reels, filtro DNS). iOS fica fora do escopo por ora (o sistema não permite launcher nem bloqueio de apps de terceiros); o código compartilhado compila com implementações no-op. Nome e `applicationId` mantidos. Uso pessoal, instalação direta (sem Play Store), o que dispensa as políticas da loja para acessibilidade/VPN/Device Admin; revisar se um dia for publicar.

## ADR-015 — Bloqueio decidido no lado nativo a partir de um snapshot de regras
O AccessibilityService e a VPN rodam mesmo com o app Flutter fechado, então não podem consultar Dart. O Dart compila um snapshot versionado (modo, janelas, pacotes por categoria, orçamentos) em arquivo JSON em `filesDir`; o Kotlin avalia com `PolicyEvaluator` puro. Casos de teste compartilhados (`test/fixtures/block_policy_cases.json`) rodam em Dart e em Kotlin para evitar divergência. Snapshot ausente/inválido: falha aberta para apps comuns, falha fechada para categoria adulta e navegadores. Lista de essenciais hardcoded que nenhuma regra bloqueia e circuit breaker contra loop de bloqueio.

## ADR-016 — Fricção para desativar a proteção
Desligar a proteção exige espera de 15 min + frase de confirmação (mais PIN/biometria do aparelho para abrir os ajustes de proteção). A espera usa `SystemClock.elapsedRealtime()`, imune a mudar a hora do sistema; mudança de relógio reinicia a espera. Pornografia não tem botão de "desbloquear" na tela de bloqueio. Não há bloqueio inviolável em Android (o usuário pode desativar serviços nos Ajustes ou resetar o aparelho); o desenho reduz o risco com Device Admin, aviso persistente ao detectar desligamento e fricção.

## ADR-017 — Filtro de sites e anúncios por VPN local com DNS familiar
`VpnService` local encaminha DNS para AdGuard DNS Family (94.140.14.15/94.140.15.16: anúncios, rastreadores e adulto) com Cloudflare Family (1.1.1.3/1.0.0.3) de reserva e lista local. Só consultas DNS saem do aparelho. Limite conhecido: anúncios de vídeo do YouTube usam os mesmos domínios do vídeo e não podem ser removidos por DNS; o app não promete isso. Só há uma VPN ativa por vez. Plano B se o spike falhar: Private DNS guiado e navegadores bloqueados sem proteção ativa.

## ADR-018 — Dados de proteção são sensíveis: só locais, sem registro de conteúdo
Lista de bloqueio, tentativas e estado de fricção ficam no aparelho, fora de backup (`allowBackup=false`/exclusões) e fora de qualquer sync futuro. O app não registra o que foi bloqueado em contexto adulto (no máximo contadores agregados opcionais), nem exibe nomes de apps adultos em notificações. Sem gamificação nem placar para proteção contra pornografia.

## ADR-019 — Backup local por área de transferência; escala de cinza opcional
O backup exporta/importa JSON genérico (todas as tabelas do Drift, em ordem de dependência, `INSERT OR REPLACE` por id) via área de transferência, sem plugins nem permissões novas. Exclui o estado de proteção (ADR-018). A escala de cinza em Foco/Dormir é opt-in e usa `WRITE_SECURE_SETTINGS`, concedida uma vez via adb; sem a permissão a opção avisa e não faz nada. Não implementados no escopo atual: widgets Android e parceiro de responsabilidade.

## ADR-020 — Pomodoro controla o modo Foco
O foco do Pomodoro liga o modo manual Foco (que já alimenta o snapshot de bloqueio) e restaura o modo anterior nas pausas e ao parar. Cada foco concluído gera uma `FocusSession` e XP único (`refId` = id da sessão).

## ADR-021 — Assinatura de release de uso pessoal
**Decisão**: o release é assinado com uma chave própria (RSA 4096, alias `agoge`) em `~/.agoge-keys/agoge-release.jks`, fora do repositório. `android/key.properties` (no `.gitignore`) aponta para ela; sem esse arquivo, o build cai na chave debug.
**Porquê**: a chave debug muda entre máquinas e impediria atualizar o app instalado. Perder a chave obriga a desinstalar o app (e perder os dados locais) para trocar de assinatura, então ela precisa de backup.

## ADR-022 — Paleta fria "glaciar" (substitui as cores do ADR-005)
**Decisão**: o tema escuro passa a usar azul-noite de fundo (#0A0F14) e superfícies azuladas, com azul-glaciar (#7DB9E8) como acento principal e verde-água (#5FC2B5) como secundário. Cores das áreas: Treino em pervinca, Trabalho em azul, Estudos em verde-água e Igreja em lavanda. As cores litúrgicas continuam as do calendário. Os componentes (cartões, botões, campos, chips, folhas e diálogos) seguem um único estilo em `ThemeData`, e o nativo (bloqueio, widgets, fallback e fundo de inicialização) usa a mesma paleta em `res/values/colors.xml`.
**Porquê**: o usuário achou o bronze e vermelho feios e prefere cores frias. O fundo de inicialização era branco e piscava na abertura de um app escuro.

## ADR-023 — Filtro DNS: consulta paralela, cache e SERVFAIL; INTERNET no release
**Decisão**: cada consulta vai aos dois servidores do AdGuard Family ao mesmo tempo, e vale a primeira resposta. Sem resposta em 700 ms, entra o Cloudflare Family; em 2,5 s, devolve SERVFAIL. As respostas ficam em cache por 2 min (chave: a pergunta, sem o ID) e o pool tem 32 threads. O leitor do túnel não morre por causa de um pacote estranho. A VPN religa depois de uma atualização do app (`MY_PACKAGE_REPLACED`). O manifesto principal declara `INTERNET`.
**Porquê**: o resolvedor primário do AdGuard às vezes leva 1,5–2,8 s, e a consulta sequencial (3 s por servidor) estourava o timeout do navegador. Além disso, o template do Flutter só declara `INTERNET` nos manifests debug/profile: no release a VPN recebia EPERM em todo socket e o navegador parava.

## ADR-024 — Horários de bloqueio nos blocos da rotina
**Decisão**: o bloqueio por horário é uma propriedade do bloco da rotina (`DayBlocks.lock`: só distrações ou tudo), com dias da semana (`weekdays`). Não existe uma segunda agenda separada. Com blocos sobrepostos, vale o bloqueio mais forte (tudo > distrações), com os liberados somados; o modo continua vindo do bloco que começou por último. No bloqueio total, abrem só os essenciais (fixos e dinâmicos), a categoria "essencial", os liberados gerais (`lockAllow`) e os apps da área do bloco. Adulto continua sempre bloqueado, e navegador liberado ainda exige o filtro. "Preciso abrir" vale com o mesmo limite diário. No nativo, apps sem atividade de launcher (chamada, permissões, diálogos) nunca são barrados pelo horário. Um horário em andamento não pode ser editado nem excluído, e a lista de liberados fica travada durante um bloqueio total.
**Porquê**: o usuário quer o trabalho todo bloqueado e o almoço livre. Os blocos já definem o "Agora" e o modo, e uma agenda paralela poderia divergir deles. Ainda falta decidir se afrouxar um horário futuro deve exigir a espera de 15 min.

## ADR-025 — "Sempre bloqueado" e regras que sobrevivem à desinstalação
**Decisão**: nova categoria de app `bloqueado` ("Sempre bloqueado"), avaliada logo depois de adulto: bloqueia em qualquer modo e horário, sem "Preciso abrir" (`BLOCK_ALWAYS` no Kotlin, `blockAlways` no Dart). Afrouxar uma regra `bloqueado` ou `adulto` (inclusive para "Livre") pede a autenticação do aparelho. As regras são guardadas por nome de pacote e nunca são apagadas quando o app é desinstalado: se ele voltar, a regra vale de novo. A tela de apps mostra as regras de apps não instalados. A regra também pode ser definida pela gaveta (segurar o app → Bloqueio).
**Porquê**: o usuário quer escolher app por app o que fica bloqueado, sem depender de horário ou modo, e que reinstalar não seja um atalho para escapar do bloqueio.

## ADR-026 — Confirmar bloqueio total que já começa
**Decisão**: salvar um horário com bloqueio total que está em vigor ou começa em até 10 minutos exige confirmação. O diálogo lista o que continua abrindo e alerta quando nenhum app está liberado. Horários para mais tarde salvam direto. Editar um horário que já era total, sem mudar faixa nem dias, não pede de novo.
**Porquê**: um bloqueio total em andamento não pode ser desfeito (ADR-024). Um erro de configuração (ex.: esquecer de liberar o app do trabalho) deixou o usuário sem o celular, e ele precisou apagar os dados do app.

## ADR-027 — Limite diário das distrações, reavaliação contínua e intenção ao abrir
**Decisão**:
- Fora de Foco, Dormir e dos horários de bloqueio, os apps de distração abrem só com intenção (para quê e por quanto tempo: 2, 5 ou 10 min) e dentro de um limite diário somado (`distractionBudget`, padrão 20 min). O Descanso deixa de liberar distrações.
- O serviço de acessibilidade reavalia o app em primeiro plano a cada 15 s, pela janela ativa, e na hora quando o snapshot muda. Assim um horário que começa, um limite que acaba ou um tempo combinado que expira pegam o app já aberto.
- A tela de bloqueio cobre o app e pega o foco de áudio. Até o Android 13 o processo é fechado (`killBackgroundProcesses`). No 14+ o sistema só deixa fechar processos do próprio app, então o app fica em segundo plano, sem tela nem áudio, e é barrado sempre que volta. Não usamos `GLOBAL_ACTION_HOME` antes da tela de bloqueio, porque o Android segura a abertura de telas depois do Home.
- As distrações e os navegadores conhecidos são marcados automaticamente na primeira vez. Aumentar o limite pede autenticação.

**Porquê**: no Descanso as distrações abriam livremente, e um bloqueio que começava com o app aberto não agia. Para quem tem ansiedade, a intenção oferece regulação (respiração, oração) em vez de só negar, sem culpa.

## ADR-028 — SOS e contador de dias limpos privado
**Contexto**: o público-alvo inclui quem tem ansiedade (TAG) e luta contra uso compulsivo do celular e de pornografia. Só negar o acesso não regula a ansiedade que puxa a recaída.
**Decisão**:
- `/sos` é um fluxo guiado e calmo: respiração com expiração longa, aterramento 5-4-3-2-1, oração, ações físicas e um fim sem culpa ("Venci" ou "Caí, recomeçar").
- O contador de dias limpos é opt-in. Fica numa tabela própria (`RecoveryEvents`), fora do backup e do sync, sem XP nem conquistas, e mostra só o número e o próximo marco.
- Pelo SOS o modo Foco vale 30 min e volta sozinho ao Normal. O fim aparece na tela (previsibilidade para TAG).
**Por quê**: a regulação no lugar da distração funciona melhor que só negar. Dado sensível não sai do aparelho. Um placar viraria fonte de vergonha.

## ADR-029 — Check-in diário (manhã e noite)
**Decisão**:
- Uma linha em `DailyCheckins` por (dia, período).
- **Manhã**: até 3 prioridades, que viram tarefas `priority: 1` só na primeira gravação, mais a intenção.
- **Noite**: vitórias, tropeços, gratidão, humor, energia, ansiedade de 1 a 5 e a caixa de preocupações. Das 0h às 4h ainda vale o dia anterior.
- A revisão semanal resume só os check-ins da noite, com uma tendência da ansiedade em texto neutro.
- Os lembretes (7h30 e 21h) são opcionais e ficam desligados por padrão.
- As preocupações e os tropeços nunca saem do aparelho: ficam em branco no backup, e a restauração preserva o texto local.
**Por quê**: clareza de manhã e descarga das preocupações à noite são técnicas simples para TAG. Poucas notificações. O que é íntimo fica só no aparelho.

## ADR-030 — Fechar brechas: Ajustes, sites das distrações e apps novos
**Decisão**:
- Com a proteção ligada, o serviço de acessibilidade fecha ("voltar") as telas dos Ajustes que desligam o Agoge por fora: informações do app, a acessibilidade, a VPN e o administrador do Agoge. A tela só é fechada quando o texto contém "Agoge" e uma ação perigosa (lista em PT/EN, sem acento). A ativação nunca é barrada.
- A VPN barra os sites dos apps de distração só quando as distrações estão bloqueadas. Fora disso o navegador segue livre (a pausa com intenção vale para os apps).
- Apps recém-instalados: navegadores e distrações conhecidas ganham regra sozinhos. Outros apps sociais ou de vídeo só pedem revisão (poderiam ser WhatsApp ou Meet). Também barra o "Desconectar" da VPN (`com.android.vpndialogs`). As Informações do app ficam fechadas, então a bateria sem restrições é pedida pelo diálogo do sistema.
**Por quê**: sem isso, a espera de 15 min para desligar seria contornável em segundos pelos Ajustes, e o navegador viraria a porta das distrações. Decidir pelo texto da tela é frágil entre fabricantes, por isso a lista de sinônimos e o teste E2E. Na dúvida, não barra (Ajustes é essencial).

## ADR-031 — Noite protegida e rotinas de acordar e dormir
**Decisão**:
- A noite protegida é um horário sintético de bloqueio total (tipo dormir) somado aos blocos da rotina, no Dart e no snapshot. O nativo reaproveita o motor de horários.
- É opt-in (padrão 23h–6h quando ligada). Afrouxar pede autenticação; apertar é livre.
- As rotinas de acordar e de dormir são listas editáveis em `AppSettings` (`routine_<período>_steps`), com o progresso guardado por dia e sem pontuação.
**Por quê**: a madrugada é a janela de mais risco para pornografia e rolagem compulsiva. Reaproveitar o horário evita uma segunda lógica de bloqueio. Opt-in porque um bloqueio total inesperado já causou um bloqueio indevido.

## ADR-032 — Menos gatilhos: desbloqueios contados, notificações seguradas, canais calmos
**Decisão**:
- Contamos só o número de desbloqueios por dia, sem horários. A tendência aparece em texto neutro, sem meta.
- As notificações das distrações são seguradas enquanto elas estão bloqueadas, e mostramos a contagem; o original não é reenviado (o Android não permite).
- As notificações do Agoge são poucas e opcionais: lembretes de bem-estar em canal de baixa importância; nenhuma com importância alta.
**Por quê**: a checagem compulsiva é alívio de ansiedade. Ver o número sem julgamento ajuda a notar o padrão, e cada notificação de distração é um gatilho a menos.

## ADR-033 — Bancos fora da VPN
**Contexto**: o Nubank (e outros bancos) recusa abrir a conta com uma VPN ligada, mesmo sendo o filtro do Agoge só de DNS.
**Decisão**: os apps da lista fixa `financeApps` (`app_folders.dart`) vão no snapshot como `vpn.bypassApps`. O serviço chama `addDisallowedApplication` para cada um instalado. Para esses apps a VPN não existe, e todo o resto continua filtrado.
**Por quê**: a lista é fixa e só tem bancos e carteiras, sem navegador (há teste para isso). Não há como o usuário acrescentar apps a ela, então não vira brecha para pornografia.
**Atualização**: quando um snapshot novo muda a lista, a VPN refaz o túnel na hora. O app regrava o snapshot a cada abertura.
**Complemento (pausa)**: fora da VPN, o Nubank ainda via a interface `tun0` e dizia que a VPN tinha "características suspeitas". Por isso a VPN entra em pausa enquanto um banco da lista está na tela (`BankPause`, chamada pelo serviço de acessibilidade) e volta no primeiro app abrível que não seja banco; o teclado não conta. Na pausa, os navegadores seguem barrados (`blockBrowsersWithoutVpn`). Ao sair do banco, a VPN volta antes da decisão sobre o próximo app.
