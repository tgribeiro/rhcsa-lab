#!/usr/bin/env bash
# Evaluador del examen 1
# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
PW="trootent"

# ------------------------------- node1 -------------------------------
t01() { net_ok node1 "$NODE1_IP" "node1.${DOMAIN}"; }
t02() { repos_ok node1; }
t03() {
  curl -s --max-time 5 "http://${NODE1_IP}:82/" | grep -q RHCSA-WEB-82-OK || { HINT="http://node1:82/ no devuelve el index.html"; return 1; }
  [[ "$(on node1 'systemctl is-enabled httpd')" == enabled ]] || { HINT="httpd no habilitado al arranque"; return 1; }
  [[ "$(on node1 getenforce)" == Enforcing ]] || { HINT="SELinux debe quedar en Enforcing"; return 1; }
}
t04() {
  on node1 "getent group sysadms" >/dev/null || { HINT="falta el grupo sysadms"; return 1; }
  on node1 "id -nG natasha" | grep -qw sysadms || { HINT="natasha no está en sysadms"; return 1; }
  on node1 "id -nG harry"   | grep -qw sysadms || { HINT="harry no está en sysadms"; return 1; }
  on node1 "id -nG sarah"   | grep -qw sysadms && { HINT="sarah NO debe estar en sysadms"; return 1; }
  on node1 "getent passwd sarah" | grep -Eq ':(/usr)?/sbin/nologin$' || { HINT="sarah debe tener shell nologin"; return 1; }
  pw_ok node1 natasha "$PW" && pw_ok node1 harry "$PW" && pw_ok node1 sarah "$PW"
}
t05() {
  [[ "$(on node1 "stat -c '%G %a' /common/admin")" == "sysadms 2770" ]] || { HINT="se espera grupo sysadms y permisos 2770"; return 1; }
}
t06() { on node1 "crontab -l -u natasha" | grep -Eq '^\s*23\s+14\s+\*\s+\*\s+\*\s+.*logger.*EX200 in progress' || { HINT="línea de cron incorrecta"; return 1; }; }
t07() {
  timer_ok node1 disk-report "03:00:00" || return 1
  on node1 "rm -f /root/disk-report.txt; systemctl start disk-report.service; test -s /root/disk-report.txt" \
    || { HINT="disk-report.service no genera /root/disk-report.txt"; return 1; }
}
t08() { chrony_ok node1; }
t09() { autofs_user_ok node1 remoteuser1; }
t10() { [[ "$(on node1 'id -u alex')" == 3456 ]] || { HINT="alex debe tener UID 3456"; return 1; }; pw_ok node1 alex "$PW"; }
t11() { has_basenames node1 /root/findfiles .jq_cache jq-notes.txt plan.txt jq.conf.bak jq-data.csv; }
t12() {
  on node1 "diff -q <(grep ich /opt/rhcsa/palabras.txt) /root/lines.txt" >/dev/null || { HINT="/root/lines.txt no coincide con grep ich"; return 1; }
}
t13() { on node1 "tar -tjf /root/backup.tar.bz2 | grep -q '^usr/local/'" || { HINT="/root/backup.tar.bz2 no es un tar.bz2 de /usr/local"; return 1; }; }
t14() {
  on node1 "test -x /usr/local/bin/mysearch" || { HINT="/usr/local/bin/mysearch no existe o no es ejecutable"; return 1; }
  on node1 "rm -f /root/myfiles.txt; /usr/local/bin/mysearch >/dev/null 2>&1; \
    diff -q <(sort /root/myfiles.txt) <(find /usr -type f -size -10k -perm -2000 | sort)" >/dev/null \
    || { HINT="la lista de /root/myfiles.txt no es la esperada"; return 1; }
}
t15() { on node1 "sudo -l -U harry" | grep -q 'NOPASSWD: ALL' || { HINT="sysadms debe tener sudo sin contraseña"; return 1; }; }
t16() { [[ "$(on node1 "su - natasha -c umask")" == 0077 ]] || { HINT="umask de natasha debe ser 0077"; return 1; }; }
t17() { [[ "$(on node1 "awk '\$1==\"PASS_MAX_DAYS\"{print \$2}' /etc/login.defs")" == 20 ]] || { HINT="PASS_MAX_DAYS debe ser 20"; return 1; }; }
t18() { on node1 "flatpak remotes --system --columns=name" | grep -qx flathub || { HINT="falta el remoto flatpak 'flathub' del sistema"; return 1; }; }

# ------------------------------- node2 -------------------------------
t19() {
  pw_ok node2 root "$PW" || return 1
  on node2 "ls -Z /etc/shadow" | grep -q shadow_t || { HINT="/etc/shadow sin contexto shadow_t (¿olvidaste /.autorelabel?)"; return 1; }
}
t20() { repos_ok node2; }
t21() {
  local s; s=$(lv_size_mib node2 myvg/vo)
  in_range "$s" 230 260 || { HINT="myvg/vo mide ${s:-?} MiB (se pide 230-260)"; return 1; }
  on node2 "findmnt -n /reports >/dev/null && test -f /reports/data.txt && \
    [ \"\$(sha256sum /reports/blob.bin | cut -d' ' -f1)\" = \"\$(cat /root/.rhcsa-blob.sha256)\" ]" \
    || { HINT="/reports no está montado o se perdieron datos"; return 1; }
  local fs; fs=$(on node2 "df -m --output=size /reports | tail -1" | tr -d ' ')
  fs_grown "$fs" "$s" || { HINT="el sistema de archivos no se agrandó (¿resize2fs / lvextend -r?)"; return 1; }
}
t22() {
  local out; out=$(on node2 "swapon --show=NAME,SIZE --bytes --noheadings")
  grep -q '/dev/vdc' <<<"$out" || { HINT="no hay swap activa en /dev/vdc tras reiniciar"; return 1; }
  local sz; sz=$(awk '/\/dev\/vdc/ {print int($2/1048576)}' <<<"$out" | head -1)
  in_range "$sz" 480 540 || { HINT="la swap nueva mide ${sz} MiB (se pide 512)"; return 1; }
  [[ $(wc -l <<<"$out") -ge 2 ]] || { HINT="la swap original dejó de estar activa"; return 1; }
}
t23() {
  [[ "$(on node2 "vgs --noheadings --units m --nosuffix -o vg_extent_size datavg" | tr -d ' ')" == 16.00 ]] \
    || { HINT="datavg debe tener PE de 16 MiB"; return 1; }
  [[ "$(on node2 "lvs --noheadings -o seg_size_pe datavg/datalv" | tr -d ' ')" == 40 ]] \
    || { HINT="datalv debe tener 40 extents"; return 1; }
  [[ "$(on node2 "findmnt -n -o FSTYPE /mnt/data")" == ext4 ]] || { HINT="/mnt/data no está montado como ext4 tras reiniciar"; return 1; }
}
t24() {
  local a r
  a=$(on node2 "tuned-adm active" | awk -F': ' '{print $2}')
  r=$(on node2 "tuned-adm recommend")
  [[ -n "$a" && "$a" == "$r" ]] || { HINT="perfil activo '$a', recomendado '$r'"; return 1; }
}
t25() { on node2 'ls /var/log/journal/$(cat /etc/machine-id)/system.journal' >/dev/null || { HINT="el journal no es persistente"; return 1; }; }

echo "${B}Examen 1 — corrección${E}"
prepare_nodes
task  1 20 node1 "Red, hostname, gateway y DNS"                    t01
task  2 14 node1 "Repositorios BaseOS/AppStream"                    t02
task  3 20 node1 "Servidor web en puerto 82 con SELinux"            t03
task  4 14 node1 "Usuarios natasha, harry, sarah y grupo sysadms"   t04
task  5 10 node1 "Directorio colaborativo /common/admin"            t05
task  6  8 node1 "Cron de natasha"                                  t06
task  7 14 node1 "Timer systemd disk-report"                        t07
task  8  8 node1 "Cliente NTP hacia classroom"                      t08
task  9 18 node1 "Autofs para remoteuser1"                          t09
task 10  6 node1 "Usuario alex UID 3456"                            t10
task 11 10 node1 "Archivos de jacques en /root/findfiles"           t11
task 12  8 node1 "grep 'ich' a /root/lines.txt"                     t12
task 13  8 node1 "Archivo /root/backup.tar.bz2"                     t13
task 14 12 node1 "Script /usr/local/bin/mysearch"                   t14
task 15 10 node1 "sudo sin contraseña para sysadms"                 t15
task 16  8 node1 "umask 077 para natasha"                           t16
task 17  6 node1 "Vencimiento de contraseñas 20 días"               t17
task 18  6 node1 "Remoto Flatpak flathub"                           t18
task 19 24 node2 "Contraseña de root reseteada"                     t19
task 20  8 node2 "Repositorios en node2"                            t20
task 21 18 node2 "Redimensionar myvg/vo a 230-260 MiB"              t21
task 22 16 node2 "Swap adicional de 512 MiB en vdc"                 t22
task 23 18 node2 "LV datalv (40 PE de 16 MiB) en /mnt/data"         t23
task 24  8 node2 "Perfil tuned recomendado"                         t24
task 25  8 node2 "Journal persistente"                              t25
summary
