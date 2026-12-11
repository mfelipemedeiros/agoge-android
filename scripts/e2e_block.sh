#!/usr/bin/env bash
# E2E do bloqueio de apps no emulador (ADR-027). Usa o build debug, que traz o
# DebugControlReceiver (só debug) para carregar regras de teste.
#
#   scripts/e2e_block.sh            # usa o primeiro emulador (-e)
#
# Restaura no fim os serviços de acessibilidade originais do emulador.
set -u
ADB="adb -e"
PKG=br.com.agoge.agoge
APP=com.google.android.calendar          # app comum fazendo papel de "distração"
APK=build/app/outputs/flutter-apk/app-debug.apk
RX="$PKG/.DebugControlReceiver"
PASS=0; FAIL=0

say() { printf '%s\n' "$*"; }
ok() { PASS=$((PASS+1)); say "  ok   $*"; }
ko() { FAIL=$((FAIL+1)); say "  FALHA $*"; }

wait_s() { # espera N segundos sem sleep em cadeia (o ambiente bloqueia sleep longo)
  local end=$(( $(date +%s) + $1 )); while [ "$(date +%s)" -lt "$end" ]; do $ADB shell true >/dev/null 2>&1; done
}
top() { $ADB shell dumpsys activity activities | grep -m1 -E "topResumedActivity|mResumedActivity" ; }
# Espera até 6 s pela tela de bloqueio no topo.
blocked() {
  for _ in 1 2 3 4 5 6; do top | grep -q BlockActivity && return 0; wait_s 1; done
  return 1
}
alive() { [ -n "$($ADB shell pidof $APP | tr -d '\r')" ]; }
snapshot() { # $1 = JSON
  local b64; b64=$(printf '%s' "$1" | base64 | tr -d '\n')
  $ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_SNAPSHOT --es b64 "$b64" >/dev/null
}
grant() { $ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_GRANT --es pkg $APP --ei seconds "$1" >/dev/null; }
usage() { $ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_USAGE --es pkg $APP --ei minutes "$1" >/dev/null; }
open_app() { $ADB shell monkey -p $APP -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; wait_s 3; }
home() { $ADB shell input keyevent KEYCODE_HOME; wait_s 1; }
reset_app() { $ADB shell am force-stop $APP; $ADB shell pm clear $PKG >/dev/null 2>&1 || true; }

json() { # $1 modo, $2 limite, $3 início do bloqueio total (vazio = sem horário), $4 "semregra"
  python3 - "$1" "$2" "${3:-}" "$APP" "${4:-}" <<'PY'
import json, sys
mode, budget, start, app, norule = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5]
sched = [] if not start else [{"weekday": None, "start": int(start), "end": (int(start) + 30) % 1440,
                               "kind": "foco", "title": "Teste", "lock": "tudo", "allow": []}]
print(json.dumps({"version": 1, "manualMode": mode, "distractionBudget": budget, "schedule": sched,
                  "rules": [] if norule else [{"pkg": app, "label": "Agenda", "category": "distracao", "budget": None}],
                  "shortForm": [], "detectors": [], "unlocksPerDay": 3,
                  "vpn": {"enabled": False, "blockBrowsersWithoutVpn": False, "domains": [],
                          "distractionDomains": [] if norule else ["instagram.com"]}}))
PY
}

# Fora de primeiro plano: no Android 14+ o processo pode seguir em cache (o
# sistema não deixa fechar app alheio), mas sem tela e sem áudio.
gone() { ! top | grep -q "$APP"; }

# Depois de `pm clear` o app fica "parado" e o Android não liga o serviço;
# um broadcast explícito tira esse estado.
arm() {
  $ADB shell pm clear $PKG >/dev/null
  $ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_RECHECK >/dev/null
  $ADB shell settings put secure enabled_accessibility_services "$PKG/$PKG.AgogeAccessibilityService"
  $ADB shell settings put secure accessibility_enabled 1
  for _ in $(seq 1 20); do
    $ADB shell dumpsys accessibility | grep -q "$PKG/.AgogeAccessibilityService\|$PKG/$PKG.AgogeAccessibilityService" && return 0
    wait_s 1
  done
  say "  aviso: serviço de acessibilidade não ligou"
}

say "== preparando"
$ADB install -r "$APK" >/dev/null || { say "falha ao instalar"; exit 1; }
ORIG=$($ADB shell settings get secure enabled_accessibility_services | tr -d '\r')
restore() {
  if [ "$ORIG" = "null" ] || [ -z "$ORIG" ]; then
    $ADB shell settings delete secure enabled_accessibility_services >/dev/null
  else
    $ADB shell settings put secure enabled_accessibility_services "$ORIG"
  fi
}
trap restore EXIT
arm

wait_s 3
say "== A: modo Foco bloqueia na abertura e fecha o app"
snapshot "$(json foco 0)"; open_app
blocked && ok "tela de bloqueio no topo" || ko "tela de bloqueio ausente: $(top)"
wait_s 2
gone && ok "app saiu da tela" || ko "app continuou na tela"
home

say "== B: Descanso não libera (pausa com intenção)"
$ADB shell am force-stop $APP
snapshot "$(json descanso 20 )"; open_app
blocked && ok "intenção antes de abrir" || ko "abriu direto no Descanso: $(top)"
home

say "== C: limite diário estourado bloqueia e fecha"
$ADB shell am force-stop $APP
usage 25; open_app
blocked && ok "bloqueio do limite" || ko "limite não bloqueou: $(top)"
wait_s 2
gone && ok "app saiu da tela" || ko "app continuou na tela"
home

say "== D: horário começa com um app comum aberto (regra nova vale na hora)"
arm
snapshot "$(json normal 0 "" semregra)"; open_app
top | grep -q "$APP" && ok "app sem regra abre" || ko "app não abriu: $(top)"
NOW=$($ADB shell date +%H:%M | tr -d '\r'); M=$((10#${NOW%%:*} * 60 + 10#${NOW##*:}))
snapshot "$(json normal 0 "$M" semregra)"
wait_s 3
blocked && ok "bloqueio do horário com o app aberto" || ko "horário não pegou o app aberto: $(top)"
wait_s 2
gone && ok "app saiu da tela" || ko "app continuou na tela"
home

say "== E: tempo combinado expira e o tique fecha o app"
$ADB shell am force-stop $APP
snapshot "$(json normal 0 )"; grant 8; open_app
top | grep -q "$APP" && ok "app aberto com tempo combinado" || ko "app não abriu: $(top)"
wait_s 25
blocked && ok "tique mostrou 'tempo combinado acabou'" || ko "tique não agiu: $(top)"
wait_s 2
gone && ok "app saiu da tela" || ko "app continuou na tela"
home

say "== F: brecha nos Ajustes (informações do Agoge) é fechada"
$ADB shell am force-stop $APP
snapshot "$(json normal 20 )"
settings_top() { top | grep -q "com.android.settings"; }
# Ajustes reaproveita a tarefa antiga (mostraria o app anterior): começa do zero.
app_info() { $ADB shell am force-stop com.android.settings; $ADB shell am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d "package:$1" >/dev/null; wait_s 6; }
app_info $PKG
settings_top && ko "Ajustes do Agoge ficaram abertos: $(top)" || ok "Ajustes do Agoge fechados"
app_info $APP
settings_top && ok "Ajustes de outro app continuam livres" || ko "Ajustes de outro app fechados: $(top)"
home
$ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_DISABLE >/dev/null
app_info $PKG
settings_top && ok "proteção desligada: Ajustes do Agoge abrem" || ko "barrou com a proteção desligada: $(top)"
$ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_ENABLE >/dev/null
home

say "== G: site da distração barrado pela VPN só quando a distração está bloqueada"
$ADB shell appops set $PKG ACTIVATE_VPN allow
$ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_VPN_START >/dev/null; wait_s 4
resolves() { $ADB shell ping -c 1 -W 2 "$1" 2>&1 | grep -q "^PING .*("; } # nome resolvido (CNAME vale)
snapshot "$(json normal 20 )"; wait_s 11
resolves www.instagram.com && ok "dentro do limite o site resolve" || ko "site barrado dentro do limite"
snapshot "$(json foco 20 )"; wait_s 11
resolves m.instagram.com && ko "site resolveu no Foco" || ok "no Foco o site é barrado"
resolves www.wikipedia.org && ok "outros sites seguem" || ko "outro site falhou"
$ADB shell am broadcast -n "$RX" -a $PKG.DEBUG_VPN_STOP >/dev/null
home

say "== H: desbloqueio da tela é contado (só o número)"
arm
unlocks() { $ADB shell run-as $PKG cat shared_prefs/agoge_protection.xml 2>/dev/null | grep -o 'name="screen_unlocks_[0-9]*" value="[0-9]*"' | grep -o 'value="[0-9]*"' | grep -o '[0-9]*' || echo 0; }
U0=$(unlocks)
$ADB shell input keyevent KEYCODE_SLEEP; wait_s 2
$ADB shell input keyevent KEYCODE_WAKEUP; wait_s 1
$ADB shell wm dismiss-keyguard; wait_s 3
U1=$(unlocks)
[ "${U1:-0}" -gt "${U0:-0}" ] && ok "desbloqueio contado ($U0 -> $U1)" || ko "desbloqueio não contado ($U0 -> $U1)"
home

say "== resultado: $PASS ok, $FAIL falhas"
[ "$FAIL" -eq 0 ]
