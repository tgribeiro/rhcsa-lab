#!/usr/bin/env bash
# Evaluador del examen 2
# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
PW="flectrag"

# ------------------------------- node1 -------------------------------
t01() {
  net_ok node1 "$NODE1_IP" "node1.${DOMAIN}" || return 1
  on node1 "ip -6 -o addr show | grep -q 'fd00:250::11/64'" || { HINT="falta la IPv6 fd00:250::11/64"; return 1; }
}
t02() { repos_ok node1; }
t03() {
  curl -s --max-time 5 "http://${NODE1_IP}:8088/" | grep -q RHCSA-WEB-8088-OK || { HINT="http://node1:8088/ no sirve /srv/web/index.html"; return 1; }
  [[ "$(on node1 'systemctl is-enabled httpd')" == enabled ]] || { HINT="httpd no habilitado"; return 1; }
  on node1 "semanage fcontext -l -C" | grep -q '^/srv/web' || { HINT="falta regla persistente semanage fcontext para /srv/web"; return 1; }
  [[ "$(on node1 getenforce)" == Enforcing ]] || { HINT="SELinux debe quedar en Enforcing"; return 1; }
}
t04() {
  [[ "$(on node1 "getent group devops" | cut -d: -f3)" == 4000 ]] || { HINT="devops debe tener GID 4000"; return 1; }
  [[ "$(on node1 'id -u ana')" == 4001 ]] || { HINT="ana debe tener UID 4001"; return 1; }
  on node1 "id -nG ana"  | grep -qw devops || { HINT="ana no está en devops"; return 1; }
  on node1 "id -nG luis" | grep -qw devops || { HINT="luis no está en devops"; return 1; }
  on node1 "getent passwd guest1" | grep -Eq ':(/usr)?/sbin/nologin$' || { HINT="guest1 debe tener shell nologin"; return 1; }
  pw_ok node1 ana "$PW" && pw_ok node1 luis "$PW" && pw_ok node1 guest1 "$PW"
}
t05() { [[ "$(on node1 "stat -c '%U %G %a' /srv/devops")" == "root devops 3770" ]] || { HINT="se espera root:devops y permisos 3770"; return 1; }; }
t06() { on node1 "crontab -l -u ana" | grep -Eq '^\s*\*/5\s+\*\s+\*\s+\*\s+(1-5|mon-fri)\s+.*date' || { HINT="línea de cron incorrecta"; return 1; }; }
t07() {
  timer_ok node1 cleanup "02:30:00" || return 1
  on node1 "touch /tmp/lab-check.tmp; systemctl start cleanup.service; test ! -e /tmp/lab-check.tmp" \
    || { HINT="cleanup.service no borra /tmp/*.tmp"; return 1; }
}
t08() { chrony_ok node1; }
t09() {
  autofs_user_ok node1 remoteuser1 && autofs_user_ok node1 remoteuser2 || return 1
  on node1 "grep -rhsE '^\s*\*' /etc/auto.* /etc/auto.master.d/ 2>/dev/null" | grep -q '&' \
    || { HINT="se pide un mapa comodín (* ... :/rhome/&)"; return 1; }
}
t10() { has_basenames node1 /root/tomfiles tom-app.log tom.ini readme.md .tom-session; }
t11() { on node1 "diff -q <(grep -i seven /opt/rhcsa/palabras.txt) /root/seven.txt" >/dev/null || { HINT="/root/seven.txt no coincide con grep -i seven"; return 1; }; }
t12() { on node1 "tar -tzf /root/etc-backup.tar.gz | grep -q '^etc/'" || { HINT="/root/etc-backup.tar.gz no es un tar.gz de /etc"; return 1; }; }
t13() {
  on node1 "test -x /usr/local/bin/sysinfo" || { HINT="/usr/local/bin/sysinfo no existe o no es ejecutable"; return 1; }
  local out; out=$(on node1 "/usr/local/bin/sysinfo")
  grep -qx "Hostname: $(on node1 'hostname')" <<<"$out" || { HINT="falta la línea 'Hostname: ...'"; return 1; }
  grep -qx "Kernel: $(on node1 'uname -r')" <<<"$out" || { HINT="falta la línea 'Kernel: ...'"; return 1; }
  on node1 "/usr/local/bin/sysinfo extra >/dev/null 2>&1; [ \$? -eq 1 ]" || { HINT="con argumentos debe salir con código 1"; return 1; }
}
t14() {
  local s; s=$(on node1 "sudo -l -U ana")
  grep -q 'NOPASSWD:.*/usr/bin/systemctl' <<<"$s" || { HINT="devops debe poder usar /usr/bin/systemctl sin contraseña"; return 1; }
  grep -q 'NOPASSWD: ALL' <<<"$s" && { HINT="devops no debe tener sudo total"; return 1; }
  return 0
}
t15() { [[ "$(on node1 "getent shadow luis" | cut -d: -f5)" == 60 ]] || { HINT="luis: máximo 60 días"; return 1; }; }
t16() {
  [[ "$(on node1 'readlink /root/hosts-link')" == /etc/hosts ]] || { HINT="/root/hosts-link debe ser simbólico a /etc/hosts"; return 1; }
  [[ "$(on node1 'stat -c %i /root/fstab-hard')" == "$(on node1 'stat -c %i /etc/fstab')" ]] || { HINT="/root/fstab-hard debe ser enlace duro de /etc/fstab"; return 1; }
}
t17() {
  on node1 "rpm -q flatpak" >/dev/null || { HINT="flatpak no instalado"; return 1; }
  on node1 "flatpak remotes --system --columns=name" | grep -qx flathub || { HINT="falta el remoto flatpak 'flathub' del sistema"; return 1; }
}

# ------------------------------- node2 -------------------------------
t18() {
  pw_ok node2 root "$PW" || return 1
  on node2 "ls -Z /etc/shadow" | grep -q shadow_t || { HINT="/etc/shadow sin contexto shadow_t (¿/.autorelabel?)"; return 1; }
}
t19() { repos_ok node2; }
t20() {
  local s; s=$(lv_size_mib node2 myvg/vo)
  in_range "$s" 300 330 || { HINT="myvg/vo mide ${s:-?} MiB (se pide 300-330)"; return 1; }
  on node2 "findmnt -n /reports >/dev/null && test -f /reports/data.txt" || { HINT="/reports no montado o sin datos"; return 1; }
  local fs; fs=$(on node2 "df -m --output=size /reports | tail -1" | tr -d ' ')
  fs_grown "$fs" "$s" || { HINT="el sistema de archivos no se agrandó (¿resize2fs / lvextend -r?)"; return 1; }
}
t21() {
  local out sz; out=$(on node2 "swapon --show=NAME,SIZE --bytes --noheadings")
  grep -q '/dev/vdc' <<<"$out" || { HINT="no hay swap activa en /dev/vdc tras reiniciar"; return 1; }
  sz=$(awk '/\/dev\/vdc/ {print int($2/1048576)}' <<<"$out" | head -1)
  in_range "$sz" 720 780 || { HINT="la swap nueva mide ${sz} MiB (se pide 750)"; return 1; }
  [[ $(wc -l <<<"$out") -ge 2 ]] || { HINT="la swap original dejó de estar activa"; return 1; }
}
t22() {
  [[ "$(on node2 "vgs --noheadings --units m --nosuffix -o vg_extent_size appvg" | tr -d ' ')" == 8.00 ]] || { HINT="appvg debe tener PE de 8 MiB"; return 1; }
  [[ "$(on node2 "lvs --noheadings -o seg_size_pe appvg/applv" | tr -d ' ')" == 60 ]] || { HINT="applv debe tener 60 extents"; return 1; }
  [[ "$(on node2 "findmnt -n -o FSTYPE /app")" == xfs ]] || { HINT="/app no está montado como xfs tras reiniciar"; return 1; }
}
t23() { on node2 "tuned-adm active" | grep -q 'throughput-performance' || { HINT="perfil tuned incorrecto"; return 1; }; }
t24() {
  on node2 "grep -qw 'audit_backlog_limit=8192' /proc/cmdline" || { HINT="el parámetro no está en /proc/cmdline tras reiniciar"; return 1; }
  [[ "$(on node2 "grubby --info=ALL | grep '^args=' | grep -vc 'audit_backlog_limit=8192'")" == 0 ]] \
    || { HINT="no todos los kernels tienen el parámetro (grubby --update-kernel=ALL)"; return 1; }
}

b01() {
  on node1 "loginctl show-user podmgr -p Linger" | grep -q 'Linger=yes' || { HINT="podmgr sin linger"; return 1; }
  on node1 "curl -s --max-time 5 http://localhost:8080/" | grep -q PODMAN-OK || { HINT="http://localhost:8080 en node1 no devuelve PODMAN-OK"; return 1; }
}

echo "${B}Examen 2 — corrección${E}"
prepare_nodes
task  1 20 node1 "Red IPv4 + IPv6, hostname, gateway y DNS"        t01
task  2 14 node1 "Repositorios BaseOS/AppStream"                    t02
task  3 20 node1 "httpd en 8088 sirviendo /srv/web con SELinux"     t03
task  4 14 node1 "Usuarios ana, luis, guest1 y grupo devops"        t04
task  5 10 node1 "Directorio /srv/devops (SGID + sticky)"           t05
task  6  8 node1 "Cron de ana (lunes a viernes cada 5 min)"         t06
task  7 14 node1 "Timer systemd cleanup"                            t07
task  8  8 node1 "Cliente NTP hacia classroom"                      t08
task  9 20 node1 "Autofs comodín para /rhome"                       t09
task 10 10 node1 "Archivos de tom en /root/tomfiles"                t10
task 11  8 node1 "grep -i 'seven' a /root/seven.txt"                t11
task 12  8 node1 "Archivo /root/etc-backup.tar.gz"                  t12
task 13 12 node1 "Script /usr/local/bin/sysinfo"                    t13
task 14 10 node1 "sudo limitado a systemctl para devops"            t14
task 15  6 node1 "Vencimiento de contraseña de luis"                t15
task 16 10 node1 "Enlaces simbólico y duro"                         t16
task 17  8 node1 "Flatpak instalado con remoto flathub"             t17
task 18 24 node2 "Contraseña de root reseteada"                     t18
task 19  8 node2 "Repositorios en node2"                            t19
task 20 18 node2 "Redimensionar myvg/vo a 300-330 MiB"              t20
task 21 16 node2 "Swap adicional de 750 MiB en vdc"                 t21
task 22 18 node2 "LV applv (60 PE de 8 MiB) en /app"                t22
task 23  8 node2 "Perfil tuned throughput-performance"              t23
task 24  8 node2 "Parámetro de kernel audit_backlog_limit"          t24
bonus B1 "Contenedor rootless de podmgr en :8080 (fuera del temario v10)" b01
summary
