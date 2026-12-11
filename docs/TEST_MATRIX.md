# Matriz de testes — Agoge

Situação em **2026-12-11** (branch `pivo-launcher`). Esta matriz diz como cada função foi testada e qual foi o resultado, e é honesta sobre o que **não** foi testado.

Legenda de tipo:
- **U**: unitário Dart (domínio puro);
- **W**: widget Dart (tela com banco em memória);
- **S**: fumaça de rotas, em 360×690 com fonte 1,0 e 1,3;
- **K**: unitário Kotlin (JVM);
- **E**: E2E nativo no emulador (`scripts/e2e_block.sh`, AVD `agoge_test`, API 35);
- **M**: manual no aparelho.

Totais da última execução:
- `flutter test`: **299 ok**;
- `flutter analyze`: limpo;
- Kotlin (`./gradlew :app:testDebugUnitTest --rerun`): **34 ok**;
- E2E: **18/18**, duas execuções seguidas;
- build release (`flutter build apk --release`): ok.

## 1. Tela inicial (launcher), gaveta, pastas e dock
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Apps em pastas automáticas; mover app; busca sem pastas | W | `pivot_pages_test` | ok | — |
| Gaveta: deslizar para cima abre, para baixo fecha | W | `pivot_pages_test` | ok | — |
| Filtros só com ícone; Compras/Finanças automáticas; pasta do usuário | W | `pivot_pages_test` | ok | — |
| Banner "proteção incompleta" e o que falta ligar | W | `pivot_pages_test` | ok | — |
| Layout em tela pequena e fonte 130% | S | `route_smoke_test` | ok após correção | estouro de 157 px (data espremida pelo XP) → data e XP empilhados, relógio sem escala, modo e "Todos os apps" em Wrap, aviso do dock compacto |
| Tela inicial padrão real, instalar/desinstalar app | M | — | **não testado** | aparelho desconectado |

## 2. Hoje, rotina, hábitos, áreas e modos
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Bloco atual e próximo da rotina modelo | W | `today_page_test` | ok | — |
| Captura rápida (área e caixa de entrada); concluir rende XP | W | `today_page_test` | ok | — |
| Hábito: marcar, XP, semana | W | `today_page_test` | ok | — |
| Rotina: modelo, editar horário, criar e remover hábito | W | `pivot_pages_test` | ok | — |
| Ajustes: áreas e modo; caminho Perfil → Ajustes → Treinos | W | `pivot_pages_test` | ok | — |
| Modo com prazo (Foco do SOS por 30 min) | W | `wellbeing_pages_test` | ok (liga o Foco; a volta sozinha não tem teste) | — |
| XP, sequência, conquistas | U | `gamification_test`, `progress_stats_test` | ok | — |

## 3. Trabalho, Estudos e foco
| Função | Tipo | Onde | Resultado |
|---|---|---|---|
| Projeto e tarefa de trabalho | W/U | `pivot_pages_test`, `work_study_*` | ok |
| Matéria, cartão e revisão espaçada | W/U | `pivot_pages_test`, `work_study_domain_test` | ok |
| Pomodoro: tela inicial e controlador | W/U | `pivot_pages_test`, `focus_controller_test` | ok |

## 4. Igreja
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Dia litúrgico offline; Angelus agenda 3 lembretes | W/U | `pivot_pages_test`, `church_domain_test` | ok | — |
| Regina Caeli no Tempo Pascal; santo do dia | W | `pivot_pages_test` | ok | — |
| Terço guiado passo a passo | W | `pivot_pages_test` | ok | botões estouravam com fonte 130% → Expanded |
| Intenções de oração | W/U | `pivot_pages_test`, `church_repository_test` | ok | — |
| Exame de consciência | S | `route_smoke_test` | só abre sem erro | — |

## 5. Treino
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Onboarding → gerador → salvar | W | `widget_test` | ok | — |
| Gerador de treino (regras) | U | `workout_generator_test`, `profile_builder_test` | ok | botões do gerador estouravam com fonte 130% → Expanded |
| Sessão: série, descanso, finalizar e XP; descartar vazia | W | `session_flow_test` | ok | — |
| Catálogo, plano, biblioteca e progresso | U | `catalog_test`, `plan_edit_test`, `library_progress_test`, `session_repository_test` | ok | — |

## 6. Proteção (bloqueio)
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Política Dart = Kotlin (fixture compartilhada) | U + K | `policy_fixture_test`, `PolicyEvaluatorTest` | ok | — |
| Distrações conhecidas marcadas sozinhas; Descanso **não** libera | W + E | `pivot_pages_test`; E2E "intenção antes de abrir" | ok | era o bug relatado (Descanso liberava) |
| Foco bloqueia e tira o app da tela | E | cenário A | ok | Android 14+ não deixa matar outro app; ele sai da tela e perde o áudio |
| Limite diário estourado bloqueia | E | cenário C | ok | — |
| Horário começando **com o app aberto** (tique de 15 s) | E | cenário D | ok | — |
| Tempo combinado expira e o tique bloqueia | E | cenário E | ok | — |
| Espera de 15 min para desligar: relógio monotônico, mudar a hora não encurta | K | `FrictionStateTest` | ok | — |
| Mudar a data do sistema zera o limite diário | — | — | **brecha conhecida** | o dia do limite vem do relógio de parede; não corrigido |
| Tique (reavaliação a cada 15 s) como função pura | — | — | **sem teste unitário** | coberto só pelos E2E D e E |
| Limite: diminuir livre, aumentar pede autenticação | W | `pivot_pages_test` | ok | — |
| Bloqueio total com confirmação; para mais tarde salva direto | W | `pivot_pages_test` | ok | — |
| Horário em vigor não pode ser editado | W | `pivot_pages_test` | ok | — |
| Bloqueio sobrevive a desinstalar/reinstalar o app | W | `pivot_pages_test` | ok | — |
| Vídeos curtos (Reels/Shorts) | K | `ShortFormEngineTest` | ok | — |
| Central de proteção: falta, serviço desligado, Private DNS, fora do Android | W | `pivot_pages_test` | ok | botão do passo espremia o título → foi para baixo do texto |
| Bateria sem restrições como passo | — | — | **sem teste dedicado** (só build) | — |
| DNS: leitura de pacotes, NXDOMAIN/SERVFAIL, subdomínios, cache | K | `DnsPacketTest` | ok | — |
| Domínio adulto barrado de fato pela VPN | — | — | **sem E2E** (só o domínio de distração, cenário G) | — |

## 7. Brechas (ADR-030)
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Ajustes do Agoge (info do app) fechados com a proteção ligada | E + K | cenário F, `SettingsGuardTest` | ok | Ajustes Compose carrega o texto tarde (até 4,5 s) → checagem por até 15 s e no tique |
| Ajustes de outro app continuam livres; proteção desligada libera | E | cenário F | ok | — |
| Sites de distração barrados na VPN só quando bloqueadas | E | cenário G | ok | ping com CNAME → regex ajustado |
| Navegador novo marcado sozinho; rede social nova só pede revisão | W | `pivot_pages_test` | ok | banner não aparecia (Future de `rootBundle` em cache) → `cache: false` |
| Textos dos Ajustes da Samsung (One UI) | M | — | **não testado** | as palavras vêm do Android puro; podem diferir na Samsung |

## 8. Noite protegida e rotinas (ADR-031)
| Função | Tipo | Onde | Resultado |
|---|---|---|---|
| Ligar é livre; bloqueia na madrugada; afrouxar exige autenticação | W + U | `pivot_pages_test`, `protection_domain_test` | ok |
| Rotina para dormir: marcar, editar, progresso do dia | W | `wellbeing_pages_test` | ok |
| Rotina para acordar | S | `route_smoke_test` | só abre sem erro (mesmo código da de dormir) |
| Tela de bloqueio da noite com SOS e oração | — | — | **não testado em tela** (só build) |

## 9. Bem-estar: SOS, dias limpos e check-in (ADR-028/029)
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Dias limpos, marcos, rótulos | U | `wellbeing_domain_test` | ok | — |
| SOS: 5 passos, "Venci"/"Caí", Foco 30 min | W | `wellbeing_pages_test` | ok | círculo de respiração estourava 24 px → sem altura fixa; Hero com SnackBar → mensagem na própria tela |
| Check-in da manhã: prioridades viram tarefas uma vez só | W + U | `wellbeing_pages_test` | ok | — |
| Check-in da noite, tendência de ansiedade na revisão | W + U | `wellbeing_*` | ok | — |
| Desligar dias limpos pede confirmação | W | `wellbeing_pages_test` | ok | — |

## 10. Menos gatilhos (ADR-032)
| Função | Tipo | Onde | Resultado |
|---|---|---|---|
| Desbloqueios contados | E | cenário H | ok |
| Tendência de desbloqueios; Uso de hoje com notificações seguradas | U + W | `protection_domain_test`, `pivot_pages_test` | ok |
| Notificações realmente seguradas de apps reais | M | — | **não testado** |

## 11. Dados, backup e migrações
| Função | Tipo | Onde | Resultado | Problema → correção |
|---|---|---|---|---|
| Migrações v4→v5, v5→v6, v6→v7, v7→v8 (as anteriores não têm teste) | U | `backup_migration_test` | ok | — |
| Backup: copia, recusa texto inválido | W | `pivot_pages_test` | ok | — |
| Campos íntimos (preocupações, quedas) fora do backup; restaurar não apaga os locais | U | `backup_migration_test` | ok | restaurar sobrescrevia com vazio → mantém o local |
| Lembretes de missões | U | `missions_reminders_test` | ok | — |

## 12. O que não foi testado (e por quê)
- **Aparelho real (etapa 6), não feito**: o aparelho físico não estava conectado. Falta validar:
  - Instagram, YouTube e Chrome reais;
  - textos dos Ajustes da One UI para a guarda;
  - VPN e Device Admin;
  - noite protegida;
  - notificações seguradas;
  - instalar e desinstalar app pela gaveta;
  - o reteste de fricção/EBADF das sessões anteriores.
- **Integração no emulador (`integration_test/`) e capturas**: não feitas. O emulador travou na parte gráfica (`screencap` sem resposta, app parado na tela de abertura). Ao reiniciar com renderização por software, ele ficou preso num diálogo de relatório de falha. A revisão visual se limitou ao teste de fumaça (estouros e exceções), sem olho humano em cores, contraste e alvos de toque.
- **Tela de bloqueio (BlockActivity)**: só tem verificação de presença no topo (E2E), sem teste de UI dos botões de intenção.
