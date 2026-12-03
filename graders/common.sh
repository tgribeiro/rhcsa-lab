#!/usr/bin/env bash
# Funciones comunes del evaluador. Se ejecuta en el host Ubuntu como root.
# Variables: REBOOT=0 para corregir sin reiniciar las VMs (por defecto reinicia,
# igual que en el examen real: lo que no persiste tras un reinicio no cuenta).

LAB_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../config.env
source "${LAB_HOME}/config.env"

KEY="${DATA_DIR}/keys/grader_ed25519"
SSH_OPTS=(-i "$KEY" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o ConnectTimeout=5 -o LogLevel=ERROR)
REBOOT=${REBOOT:-1}
PASS_MARK=210
# Texto para las pistas: "tras el reinicio" solo si de verdad se reinició
if [[ "$REBOOT" == 1 ]]; then AFTER_BOOT="tras el reinicio"; else AFTER_BOOT="(corrección con REBOOT=0, sin reiniciar)"; fi

declare -A REACH=()
SCORE=0; MAX=0; NPASS=0; NFAIL=0; HINT=""
G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; B=$'\e[1m'; E=$'\e[0m'

ip_of() { case $1 in node1) echo "$NODE1_IP" ;; node2) echo "$NODE2_IP" ;; esac; }

# Ejecuta un comando en un nodo (como root, con la llave del evaluador)
on() {
  local n=$1; shift
  [[ ${REACH[$n]:-0} == 1 ]] || return 255
  timeout 90 ssh "${SSH_OPTS[@]}" "root@$(ip_of "$n")" "$@" 2>/dev/null
}

probe() {   # ¿responde SSH?
  timeout 10 ssh "${SSH_OPTS[@]}" "root@$(ip_of "$1")" true 2>/dev/null
}

boot_id() { timeout 10 ssh "${SSH_OPTS[@]}" "root@$(ip_of "$1")" cat /proc/sys/kernel/random/boot_id 2>/dev/null; }

prepare_nodes() {
  local n old new i state
  for n in node1 node2; do
    state=$(virsh domstate "$n" 2>/dev/null)
    if [[ "$state" != "running" ]]; then
      echo "  $n está '$state': encendiendo..."
      virsh start "$n" >/dev/null 2>&1
      old="none"
    elif [[ "$REBOOT" == 1 ]]; then
      old=$(boot_id "$n" || echo "none")
      echo "  Reiniciando $n para verificar persistencia..."
      virsh reboot "$n" >/dev/null 2>&1
      sleep 15
    else
      old="skip"
    fi
    REACH[$n]=0
    for i in $(seq 1 25); do      # hasta ~5 min
      if probe "$n"; then
        new=$(boot_id "$n")
        if [[ "$old" == "skip" || "$old" == "none" || "$new" != "$old" ]]; then REACH[$n]=1; break; fi
      fi
      sleep 7
    done
    if [[ ${REACH[$n]} == 1 ]]; then
      echo "  $n: accesible por SSH en $(ip_of "$n")"
    else
      echo "  ${R}$n: NO accesible por SSH en $(ip_of "$n")${E} (sus tareas fallarán)"
    fi
  done
  echo
}

# task <id> <puntos> <nodo> "<descripción>" <función>
task() {
  local id=$1 pts=$2 node=$3 desc=$4 fn=$5
  HINT=""
  MAX=$((MAX + pts))
  if "$fn"; then
    SCORE=$((SCORE + pts)); NPASS=$((NPASS + 1))
    printf '%s[PASS]%s %2s %-6s %-58s %3s/%s\n' "$G" "$E" "$id" "$node" "$desc" "$pts" "$pts"
  else
    NFAIL=$((NFAIL + 1))
    printf '%s[FAIL]%s %2s %-6s %-58s %3s/%s\n' "$R" "$E" "$id" "$node" "$desc" 0 "$pts"
    [[ -n "$HINT" ]] && printf '            %s↳ %s%s\n' "$Y" "$HINT" "$E"
  fi
  return 0
}

# bonus <id> "<descripción>" <función>   (no suma al puntaje)
bonus() {
  local id=$1 desc=$2 fn=$3
  HINT=""
  if "$fn"; then printf '%s[BONO]%s %2s %-65s OK\n' "$G" "$E" "$id" "$desc"
  else printf '%s[BONO]%s %2s %-65s --\n' "$Y" "$E" "$id" "$desc"
       [[ -n "$HINT" ]] && printf '            %s↳ %s%s\n' "$Y" "$HINT" "$E"; fi
  return 0
}

summary() {
  echo
  echo "${B}-------------------------------------------------------------------------------${E}"
  printf '%sPuntaje: %d / %d%s   (%d tareas OK, %d con fallas — se aprueba con %d)\n' \
    "$B" "$SCORE" "$MAX" "$E" "$NPASS" "$NFAIL" "$PASS_MARK"
  if (( SCORE >= PASS_MARK )); then echo "${G}${B}RESULTADO: APROBADO${E}"
  else echo "${R}${B}RESULTADO: NO APROBADO${E}"; fi
  echo "${B}-------------------------------------------------------------------------------${E}"
}

# ----------------------------- helpers --------------------------------

# Verifica la contraseña de un usuario comparando el hash de /etc/shadow
pw_ok() {   # nodo usuario contraseña
  local h calc
  h=$(on "$1" "getent shadow '$2'" | cut -d: -f2)
  [[ -n "$h" && "$h" != '!'* && "$h" != '*'* ]] || { HINT="$2 no tiene contraseña válida"; return 1; }
  calc=$(perl -e 'print crypt($ARGV[0], $ARGV[1])' "$3" "$h")
  [[ "$calc" == "$h" ]] || { HINT="la contraseña de $2 no es la pedida"; return 1; }
}

in_range() { awk -v v="$1" -v lo="$2" -v hi="$3" 'BEGIN { exit !(v+0 >= lo && v+0 <= hi) }'; }
# ¿El FS ocupa el LV? (df ≥ 85 % del tamaño del LV; tolera lo reservado por el FS)
fs_grown() { awk -v f="$1" -v l="$2" 'BEGIN { exit !(f+0 > 0 && f+0 >= (l+0)*0.85) }'; }

# Repos BaseOS y AppStream apuntando a classroom, con gpgcheck activo y usables
repos_ok() {
  local n=$1 urls
  urls=$(on "$n" "grep -rhiE '^\s*baseurl' /etc/yum.repos.d/ 2>/dev/null")
  grep -q '/repo/BaseOS' <<<"$urls" && grep -q '/repo/AppStream' <<<"$urls" \
    || { HINT="faltan baseurl .../repo/BaseOS y/o .../repo/AppStream"; return 1; }
  if on "$n" "grep -rqiE '^\s*gpgcheck\s*=\s*(0|false|no)' /etc/yum.repos.d/"; then
    HINT="gpgcheck está deshabilitado"; return 1
  fi
  on "$n" "dnf -q clean all >/dev/null; dnf -q makecache >/dev/null" \
    || { HINT="'dnf makecache' falla (¿URL o gpgkey incorrectos?)"; return 1; }
}

net_ok() {   # nodo ip hostname
  local n=$1 ip=$2 fqdn=$3
  [[ ${REACH[$n]} == 1 ]] || { HINT="no hay SSH a $ip $AFTER_BOOT"; return 1; }
  [[ "$(on "$n" "cat /etc/hostname" | tr -d '[:space:]')" == "$fqdn" ]] || { HINT="hostname distinto de $fqdn"; return 1; }
  on "$n" "ip -4 -o addr show | grep -q ' ${ip}/24 '" || { HINT="IP ${ip}/24 no configurada"; return 1; }
  on "$n" "ip route | grep -q '^default via ${CLASSROOM_IP}'" || { HINT="gateway incorrecto"; return 1; }
  on "$n" "grep -q '^nameserver ${CLASSROOM_IP}' /etc/resolv.conf" || { HINT="DNS incorrecto"; return 1; }
}

has_basenames() {   # nodo dir nombre...
  local n=$1 d=$2; shift 2
  local list f
  list=$(on "$n" "ls -A '$d' 2>/dev/null")
  [[ -n "$list" ]] || { HINT="$d vacío o inexistente"; return 1; }
  for f in "$@"; do grep -qxF "$f" <<<"$list" || { HINT="falta $f en $d"; return 1; }; done
}

timer_ok() {   # nodo nombre-timer patrón-calendario
  local n=$1 t=$2 cal=$3
  [[ "$(on "$n" "systemctl is-enabled $t.timer")" == "enabled" ]] || { HINT="$t.timer no está habilitado"; return 1; }
  [[ "$(on "$n" "systemctl is-active $t.timer")" == "active" ]] || { HINT="$t.timer no está activo"; return 1; }
  on "$n" "systemctl show $t.timer -p TimersCalendar" | grep -q "$cal" || { HINT="OnCalendar no coincide con $cal"; return 1; }
}

chrony_ok() {
  on "$1" "systemctl is-enabled chronyd" | grep -q enabled || { HINT="chronyd no habilitado"; return 1; }
  on "$1" "chronyc -n sources" | grep -q "${CLASSROOM_IP}" || { HINT="chrony no usa classroom como fuente"; return 1; }
}

autofs_user_ok() {   # nodo usuario
  local n=$1 u=$2
  on "$n" "systemctl is-enabled autofs" | grep -q enabled || { HINT="autofs no habilitado"; return 1; }
  on "$n" "su - $u -c 'cat ~/LEEME.txt'" >/dev/null || { HINT="$u no accede a su home automontado"; return 1; }
  on "$n" "su - $u -c 'touch ~/.lab-rw && rm -f ~/.lab-rw'" || { HINT="el home de $u no es de lectura/escritura"; return 1; }
  on "$n" "findmnt -n -o SOURCE /rhome/$u" | grep -Eq "classroom|${CLASSROOM_IP}" || { HINT="/rhome/$u no viene de classroom"; return 1; }
}

lv_size_mib() { on "$1" "lvs --noheadings --units m --nosuffix -o lv_size $2" | tr -d ' '; }

# Tamaño de un LV en extents de su VG (sirve aunque el LV tenga varios segmentos)
lv_extents() {   # nodo vg/lv
  on "$1" "lvs --noheadings -o lv_size,vg_extent_size --units b --nosuffix $2" \
    | awk 'NF==2 && $2>0 {printf "%d", $1/$2}'
}

# ¿El LV/VG tiene algún PV en una partición de /dev/vdc?
vg_on_vdc() {   # nodo vg
  on "$1" "pvs --noheadings -o pv_name,vg_name" | awk -v vg="$2" '$2==vg && $1 ~ /^\/dev\/vdc[0-9]+$/ {f=1} END {exit !f}'
}
