#!/usr/bin/env bash
# Evaluador del examen 3 — Mock Exam 1 de Udemy (preguntas textuales)
# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
PW="password"                      # contraseña de los usuarios de la pregunta 4
NODE1_IP="${NODE1_UDEMY_IP}"       # la pregunta 1 deja node1 en .50 (common.sh usa NODE1_IP)
SSHX=(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR)

# ------------------------------- node1 -------------------------------
t01() {
  local net=${NET_PREFIX}
  [[ ${REACH[node1]} == 1 ]] || { HINT="no hay SSH a ${NODE1_IP} $AFTER_BOOT"; return 1; }
  [[ "$(on node1 "cat /etc/hostname" | tr -d '[:space:]')" == "rhel-node1.${UDEMY_DOMAIN}" ]] || { HINT="hostname distinto de rhel-node1.${UDEMY_DOMAIN}"; return 1; }
  on node1 "ip -4 -o addr show | grep -q ' ${net}.50/24 '" || { HINT="IP ${net}.50/24 no configurada"; return 1; }
  on node1 "ip route | grep -q '^default via ${net}.1 '" || { HINT="el gateway debe ser ${net}.1"; return 1; }
  on node1 "grep -q '^nameserver 8\.8\.8\.8' /etc/resolv.conf" || { HINT="el DNS debe ser 8.8.8.8"; return 1; }
  on node1 "grep -Eq '^search\s.*\bexample\.local\b' /etc/resolv.conf" || { HINT="falta el dominio de búsqueda example.local"; return 1; }
}
t02() {
  local urls
  urls=$(on node1 "grep -rhiE '^\s*baseurl' /etc/yum.repos.d/ 2>/dev/null")
  grep -q 'https://repo\.example\.com/rhel9_10/BaseOS' <<<"$urls" && grep -q 'https://repo\.example\.com/rhel9_10/AppStream' <<<"$urls" \
    || { HINT="faltan baseurl https://repo.example.com/rhel9_10/{BaseOS,AppStream}"; return 1; }
  on node1 "dnf -q clean all >/dev/null; dnf -q makecache >/dev/null" || { HINT="'dnf makecache' falla con los repos configurados"; return 1; }
  on node1 "dnf -q repolist --enabled" | grep -q . || { HINT="no hay repositorios habilitados"; return 1; }
}
t03() {
  local msg='Welcome to the Apache Web Server!'
  curl -s --max-time 5 "http://${NODE1_IP}:85/" | grep -qF "$msg" || { HINT="http://${NODE1_IP}:85/ no responde '$msg' desde afuera (¿firewall / semanage port?)"; return 1; }
  on node1 "curl -s --max-time 5 http://localhost:85/" | grep -qF "$msg" || { HINT="no responde en localhost:85"; return 1; }
  [[ "$(on node1 'systemctl is-enabled httpd')" == enabled ]] || { HINT="httpd no habilitado al arranque"; return 1; }
  [[ "$(on node1 getenforce)" == Enforcing ]] || { HINT="SELinux debe quedar en Enforcing"; return 1; }
}
t04() {
  [[ "$(on node1 "getent group admins" | cut -d: -f3)" == 3500 ]] || { HINT="admins debe tener GID 3500"; return 1; }
  on node1 "getent group users" >/dev/null || { HINT="falta el grupo users"; return 1; }
  [[ "$(on node1 'id -u harry')" == 3455 ]] || { HINT="harry debe tener UID 3455"; return 1; }
  [[ "$(on node1 'id -gn harry')" == admins ]] || { HINT="el grupo primario de harry debe ser admins"; return 1; }
  on node1 "id -nG harry" | grep -qw users || { HINT="harry debe tener users como grupo secundario"; return 1; }
  [[ "$(on node1 'id -u natasha')" == 3456 ]] || { HINT="natasha debe tener UID 3456"; return 1; }
  on node1 "id -nG natasha" | grep -qw admins && on node1 "id -nG natasha" | grep -qw users || { HINT="natasha debe estar en admins y users"; return 1; }
  on node1 "id sarah" >/dev/null || { HINT="falta el usuario sarah"; return 1; }
  on node1 "id -nG sarah" | grep -qw admins && { HINT="sarah NO debe estar en admins"; return 1; }
  on node1 "getent passwd sarah" | grep -Eq ':(/usr)?/sbin/nologin$|:(/usr)?/bin/false$' || { HINT="sarah no debe tener shell interactiva"; return 1; }
  on node1 "id -nG bruce" | grep -qw admins || { HINT="bruce debe estar en admins"; return 1; }
  on node1 "test -d \$(getent passwd bruce | cut -d: -f6)" || { HINT="bruce no tiene directorio home"; return 1; }
  pw_ok node1 harry "$PW" && pw_ok node1 natasha "$PW" && pw_ok node1 sarah "$PW" && pw_ok node1 bruce "$PW"
}
t05() {
  [[ "$(on node1 "stat -c '%U %G %a' /groups/admins")" == "root admins 2770" ]] || { HINT="/groups/admins: se espera root:admins, rwx propietario y grupo, SGID, nada para otros"; return 1; }
  [[ "$(on node1 "stat -c '%G %a' /groups/users")" == "users 1770" ]] || { HINT="/groups/users: se espera grupo users, rwx propietario y grupo, sticky, nada para otros"; return 1; }
}
t06() {
  local u
  on node1 "systemctl is-enabled autofs" | grep -q enabled || { HINT="autofs no habilitado"; return 1; }
  for u in john mary; do
    on node1 "test -f /homes/remote/$u/file1.txt" || { HINT="/homes/remote/$u no monta server.example.com:/exports/home/$u"; return 1; }
  done
  on node1 "findmnt -n -o SOURCE /homes/remote/john" | grep -Eq "server\.example\.com|${CLASSROOM_IP}" || { HINT="/homes/remote/john no viene de server.example.com"; return 1; }
  on node1 "grep -hsE '^\s*/homes' /etc/auto.master /etc/auto.master.d/*.autofs; grep -hsE '^\s*timeout\s*=' /etc/autofs.conf" \
    | grep -Eq '(-{1,2}timeout[= ]+60\b)|(^\s*timeout\s*=\s*60\b)' || { HINT="falta el timeout de 60 s (--timeout=60)"; return 1; }
  on node1 "grep -hs 'exports/home' /etc/fstab" | grep -q . && { HINT="no se debe montar a mano ni en fstab"; return 1; }
  return 0
}
t07() { on node1 "crontab -l -u bruce" | grep -Eq '^\s*45\s+0?0\s+\*\s+\*\s+\*\s+.*echo.*EX200 Practice Test!' || { HINT="cron de bruce: se espera '45 0 * * * echo \"EX200 Practice Test!\"'"; return 1; }; }
t08() {
  local acl
  [[ "$(on node1 "stat -c '%U %G' /var/tmp/fstab")" == "root admins" ]] || { HINT="/var/tmp/fstab debe ser root:admins"; return 1; }
  acl=$(on node1 "getfacl -cp /var/tmp/fstab")
  grep -Eq '^(user|group|other|mask)?:[^:]*:..x' <<<"$acl" && { HINT="nadie debe tener permiso de ejecución"; return 1; }
  grep -qx 'user::rw-'          <<<"$acl" || { HINT="el dueño debe tener rw-"; return 1; }
  grep -qx 'group::rw-'         <<<"$acl" || { HINT="el grupo dueño debe tener rw-"; return 1; }
  grep -qx 'user:harry:rw-'     <<<"$acl" || { HINT="harry debe tener rw por ACL"; return 1; }
  grep -qx 'user:bruce:r--'     <<<"$acl" || { HINT="bruce debe tener solo lectura por ACL"; return 1; }
  grep -qx 'user:natasha:---'   <<<"$acl" || { HINT="natasha no debe tener permisos (ACL ---)"; return 1; }
  grep -qx 'other::r--'         <<<"$acl" || { HINT="otros deben tener solo lectura"; return 1; }
  on node1 "su - harry -s /bin/sh -c 'test -w /var/tmp/fstab'" >/dev/null || { HINT="harry no puede escribir (¿máscara ACL?)"; return 1; }
}
t09() {
  local srcs
  on node1 "systemctl is-enabled chronyd" | grep -q enabled || { HINT="chronyd no habilitado"; return 1; }
  on node1 "systemctl is-active chronyd" | grep -q '^active' || { HINT="chronyd no está activo"; return 1; }
  srcs=$(on node1 "cat /etc/chrony.conf /etc/chrony.d/*.conf 2>/dev/null | grep -E '^\s*(server|pool|peer)\s'")
  grep -q 'time\.google\.com' <<<"$srcs" || { HINT="time.google.com no está configurado en chrony"; return 1; }
  grep -v 'time\.google\.com' <<<"$srcs" | grep -q . && { HINT="time.google.com debe ser la única fuente"; return 1; }
  on node1 "chronyc -n sources 2>/dev/null" | grep -Eq '^\^' || { HINT="chrony no tiene fuentes cargadas (¿resuelve time.google.com?)"; return 1; }
  return 0
}
t10() {
  # Pedido: archivos regulares de /etc > 900 KB y < 5 MB. Se exigen los que cumplen ambas lecturas
  # de find (-size -5M redondea a MiB: < 4 MiB) y se toleran los de 4-5 MiB.
  local r
  r=$(on node1 bash -s <<'EOF'
export LC_ALL=C; d=/find/largefiles
[ -d "$d" ] || { echo NODIR; exit; }
lo=$((900*1024)); hi=$((5*1024*1024)); hs=$((4*1024*1024))
src=$(find /etc -type f -size +900k -printf '%s\t%f\t%U %G %m\t%T@\n' | awk -F'\t' -v hi=$hi '$1<hi')
req=$(echo "$src" | awk -F'\t' -v hs=$hs 'NF && $1<=hs {print $2}' | sort -u)
okn=$(echo "$src" | awk -F'\t' 'NF {print $2}' | sort -u)
got=$(find "$d" -type f -printf '%f\n' | sort -u)
miss=$(comm -23 <(echo "$req") <(echo "$got") | grep -c .)
extra=$(comm -13 <(echo "$okn") <(echo "$got") | grep -c .)
bad=0
while IFS=$'\t' read -r f own mt ct; do
  [ -n "$f" ] || continue
  echo "$src" | awk -F'\t' -v f="$f" -v o="$own" '$2==f && $3==o {ok=1} END {exit !ok}' || { bad=$((bad+1)); continue; }
  # mtime idéntico al de un original con ese nombre; si el original cambió después de copiarlo,
  # alcanza con que la copia conserve una fecha anterior a su ctime (cp sin -p deja mtime = ahora)
  echo "$src" | awk -F'\t' -v f="$f" -v m="$mt" '$2==f && int($4)==int(m) {ok=1} END {exit !ok}' && continue
  echo "$src" | awk -F'\t' -v f="$f" -v m="$mt" -v c="$ct" '$2==f && $4>m && c-m>2 {ok=1} END {exit !ok}' || bad=$((bad+1))
done < <(find "$d" -type f -printf '%f\t%U %G %m\t%T@\t%C@\n')
echo "$miss $extra $bad $(echo "$req" | grep -c .)"
EOF
)
  [[ "$r" != NODIR && -n "$r" ]] || { HINT="/find/largefiles no existe"; return 1; }
  local miss extra bad nreq; read -r miss extra bad nreq <<<"$r"
  (( nreq >= 1 ))  || { HINT="ERROR DEL EVALUADOR: no hay archivos de /etc en el rango"; return 1; }
  (( miss == 0 ))  || { HINT="faltan $miss de $nreq archivos de /etc entre 900 KB y 5 MB"; return 1; }
  (( extra == 0 )) || { HINT="hay $extra archivos en /find/largefiles fuera del criterio"; return 1; }
  (( bad == 0 ))   || { HINT="$bad archivos no conservan dueño, permisos o fechas (¿cp -a / cp -p?)"; return 1; }
}
t11() {
  on node1 "grep -Eqw 'rhgb|quiet' /proc/cmdline" && { HINT="rhgb/quiet siguen en /proc/cmdline $AFTER_BOOT"; return 1; }
  [[ "$(on node1 "grubby --info=ALL | grep '^args=' | grep -Ecw 'rhgb|quiet'")" == 0 ]] \
    || { HINT="algún kernel conserva rhgb/quiet (grubby --update-kernel=ALL --remove-args='rhgb quiet')"; return 1; }
}
t12() {
  on node1 "gzip -t /root/backup.tar.gz" || { HINT="/root/backup.tar.gz no existe o no es gzip"; return 1; }
  on node1 "tar -tzf /root/backup.tar.gz | grep -q '^/\?var/tmp/'" || { HINT="el archivo no contiene var/tmp/"; return 1; }
}
t13() { [[ "$(on node1 "su - bruce -c umask")" == 0277 ]] || { HINT="umask de bruce debe ser 0277 (archivos r--------, directorios r-x------)"; return 1; }; }
t14() {
  [[ "$(on node1 "awk '\$1==\"PASS_MAX_DAYS\"{v=\$2} END{print v}' /etc/login.defs")" == 30 ]] || { HINT="PASS_MAX_DAYS debe ser 30"; return 1; }
  [[ "$(on node1 "awk '\$1==\"PASS_MIN_LEN\"{v=\$2} END{print v}' /etc/login.defs")" == 9 ]] \
    || on node1 "cat /etc/security/pwquality.conf /etc/security/pwquality.conf.d/*.conf 2>/dev/null" | grep -Eq '^\s*minlen\s*=\s*9\s*$' \
    || { HINT="falta el largo mínimo 9 (PASS_MIN_LEN o minlen en pwquality)"; return 1; }
}
t15() {
  on node1 "id jane" >/dev/null || { HINT="falta el usuario jane"; return 1; }
  on node1 "sudo -l -U jane" | grep -Eq '\)\s+(PASSWD:\s+|NOPASSWD:\s+)?ALL\s*$' || { HINT="jane debe poder usar sudo"; return 1; }
  on node1 "cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null" | grep -Eq '^\s*%admins\s.*NOPASSWD:\s*ALL\s*$' \
    || { HINT="falta la regla %admins ... NOPASSWD: ALL"; return 1; }
  on node1 "sudo -l -U bruce" | grep -q 'NOPASSWD: ALL' || { HINT="los miembros de admins no tienen sudo sin contraseña"; return 1; }
}
t16() {
  on node1 "find /home/jane -name search_bash.sh -type f | grep -q ." || { HINT="falta search_bash.sh en el home de jane"; return 1; }
  on node1 "grep -rlsq search_bash /etc/profile /etc/profile.d /etc/bashrc" && { HINT="no se deben tocar scripts de login del sistema"; return 1; }
  on node1 "rm -f /home/jane/bash-users.txt; su - jane -c true >/dev/null 2>&1; diff -q <(grep bash /etc/passwd) /home/jane/bash-users.txt" >/dev/null \
    || { HINT="al iniciar sesión jane no se genera ~/bash-users.txt con grep bash /etc/passwd"; return 1; }
}

# ------------------------------- node2 -------------------------------
t17() {
  pw_ok node2 root rootpass || return 1
  on node2 "ls -Z /etc/shadow" | grep -q shadow_t || { HINT="/etc/shadow sin contexto shadow_t (¿/.autorelabel?)"; return 1; }
}
# PV de un VG en un disco secundario (no vda)
vg_secondary() { on node2 "pvs --noheadings -o pv_name,vg_name" | awk -v vg="$1" '$2==vg && $1 ~ /^\/dev\/vd[b-z][0-9]+$/ {n++} END {print n+0}'; }
t18() {
  (( $(vg_secondary vgstore) >= 1 )) || { HINT="vgstore debe estar en una partición LVM del disco secundario"; return 1; }
  [[ "$(on node2 "vgs --noheadings --units m --nosuffix -o vg_extent_size vgstore" | tr -d ' ')" == 8.00 ]] || { HINT="vgstore debe tener PE de 8 MiB"; return 1; }
  local e; e=$(lv_extents node2 vgstore/lvdata)
  [[ "$e" == 50 || "$e" == 85 ]] || { HINT="lvdata tiene ${e:-?} extents (50; 85 tras la pregunta 20)"; return 1; }
  [[ "$(on node2 "findmnt -n -o FSTYPE /mnt/data")" == ext4 ]] || { HINT="/mnt/data no está montado como ext4 $AFTER_BOOT"; return 1; }
  local dev; dev=$(on node2 "readlink -f /dev/vgstore/lvdata")
  [[ -n "$dev" && "$(on node2 "readlink -f \$(findmnt -n -o SOURCE /mnt/data)")" == "$dev" ]] || { HINT="lo montado en /mnt/data no es vgstore/lvdata"; return 1; }
  [[ "$(on node2 "readlink -f \$(findmnt -sn --evaluate -o SOURCE /mnt/data)")" == "$dev" ]] || { HINT="/etc/fstab no monta lvdata en /mnt/data"; return 1; }
}
t19() {
  local out sz; out=$(on node2 "swapon --show=NAME,SIZE --bytes --noheadings")
  grep -Eq '/dev/vd[b-z][0-9]' <<<"$out" || { HINT="no hay swap activa en una partición del disco secundario $AFTER_BOOT"; return 1; }
  sz=$(awk '$1 ~ /\/dev\/vd[b-z][0-9]/ {print int($2/1048576)}' <<<"$out" | head -1)
  in_range "$sz" 480 540 || { HINT="la swap nueva mide ${sz} MiB (se pide 512)"; return 1; }
  [[ $(wc -l <<<"$out") -ge 2 ]] || { HINT="la swap original dejó de estar activa"; return 1; }
  on node2 "findmnt -sn -t swap -o SOURCE | wc -l" | awk '{exit !($1>=2)}' || { HINT="la swap nueva no está en /etc/fstab"; return 1; }
}
t20() {
  local e s fs
  (( $(vg_secondary vgstore) >= 2 )) || { HINT="vgstore debe incluir una tercera partición (vgextend)"; return 1; }
  e=$(lv_extents node2 vgstore/lvdata)
  [[ "$e" == 85 ]] || { HINT="lvdata tiene ${e:-?} extents (se piden 85)"; return 1; }
  on node2 "findmnt -n /mnt/data >/dev/null && touch /mnt/data/.lab-rw && rm -f /mnt/data/.lab-rw" || { HINT="/mnt/data no está montado o no se puede usar"; return 1; }
  s=$(lv_size_mib node2 vgstore/lvdata)
  fs=$(on node2 "df -m --output=size /mnt/data | tail -1" | tr -d ' ')
  fs_grown "$fs" "$s" || { HINT="el sistema de archivos no se agrandó (¿resize2fs / lvextend -r?)"; return 1; }
}
t21() {
  local a r
  a=$(on node2 "tuned-adm active" | awk -F': ' '{print $2}')
  r=$(on node2 "tuned-adm recommend")
  [[ -n "$a" && "$a" == "$r" ]] || { HINT="perfil activo '$a', recomendado '$r'"; return 1; }
}
t22() {
  local rem
  on node2 "rpm -q flatpak" >/dev/null || { HINT="flatpak no instalado"; return 1; }
  rem=$(on node2 "flatpak remotes --system --columns=name")
  grep -qx flathub <<<"$rem" || { HINT="falta el remoto flathub del sistema"; return 1; }
  grep -qx rhel    <<<"$rem" || { HINT="falta el remoto rhel del sistema"; return 1; }
}
t23() {
  on node2 "getsebool httpd_can_network_connect" | grep -q -- '--> on' || { HINT="httpd_can_network_connect está off $AFTER_BOOT"; return 1; }
  on node2 "semanage boolean -l -C" | grep -q '^httpd_can_network_connect' || { HINT="el booleano no es persistente (setsebool -P)"; return 1; }
  on node2 'ls /var/log/journal/$(cat /etc/machine-id)/system.journal' >/dev/null || { HINT="el journal no es persistente"; return 1; }
}
t24() {
  on node2 "ssh ${SSHX[*]} natasha@${NODE1_IP} true" >/dev/null 2>&1 || { HINT="root@node2 no entra por SSH con clave a natasha@node1"; return 1; }
  [[ "$(on node1 "stat -c %U /home/natasha/fstab")" == natasha ]] || { HINT="falta /home/natasha/fstab propiedad de natasha en node1"; return 1; }
  on node1 "su - natasha -s /bin/sh -c 'test -r ~/fstab && test -w ~/fstab'" || { HINT="natasha debe poder leer y escribir ~/fstab"; return 1; }
  # Cada línea de la copia debe existir en el /etc/fstab de node2 (pudo copiarse antes de Q18/Q19)
  local cp_ fs_
  cp_=$(on node1 "cat /home/natasha/fstab"); fs_=$(on node2 "cat /etc/fstab")
  [[ -n "$cp_" ]] && [[ -z "$(LC_ALL=C comm -23 <(LC_ALL=C sort -u <<<"$cp_") <(LC_ALL=C sort -u <<<"$fs_"))" ]] \
    || { HINT="~natasha/fstab no es una copia del /etc/fstab de node2"; return 1; }
}
t25a() {
  local line="EX200 Mock Practice 1 Complete!" q id when today
  # Si ya pasó la hora, el trabajo se ejecutó: alcanza con la línea en el archivo
  on node2 "grep -qxF '$line' /home/russ/practice.log 2>/dev/null" && return 0
  today=$(on node2 "date +%F")
  q=$(on node2 "su - russ -c atq 2>/dev/null" | grep -E '^[0-9]+\s' | grep -w russ)
  [[ -n "$q" ]] || { HINT="russ no tiene trabajos at pendientes ni la línea en ~/practice.log"; return 1; }
  while IFS= read -r l; do
    id=$(awk '{print $1}' <<<"$l"); when=$(awk '{print $2, $3, $4, $5, $6}' <<<"$l")
    [[ "$(date -d "$when" '+%F %T' 2>/dev/null)" == "$today 21:30:00" ]] || continue
    on node2 "su - russ -c 'at -c $id' 2>/dev/null" | grep -F "$line" | grep -q 'practice.log' && return 0
  done <<<"$q"
  HINT="ningún trabajo at de russ para hoy 21:30 agrega la línea a /home/russ/practice.log"; return 1
}
t25b() {
  on node2 "test -x /usr/local/bin/log.sh && grep -q 'logger' /usr/local/bin/log.sh && grep -qF 'RHCSA Practice Exam 1 Complete!' /usr/local/bin/log.sh" \
    || { HINT="/usr/local/bin/log.sh debe ser ejecutable y usar logger con el mensaje"; return 1; }
  [[ "$(on node2 "systemctl show log.service -p Type --value")" == oneshot ]] || { HINT="log.service debe ser Type=oneshot"; return 1; }
  on node2 "systemctl show log.service -p ExecStart --value" | grep -q '/usr/local/bin/log.sh' || { HINT="log.service debe ejecutar /usr/local/bin/log.sh"; return 1; }
  [[ "$(on node2 "systemctl show log.timer -p Triggers --value")" == log.service ]] || { HINT="log.timer debe activar log.service"; return 1; }
  [[ "$(on node2 "systemctl is-enabled log.timer")" == enabled ]] || { HINT="log.timer no está habilitado"; return 1; }
  [[ "$(on node2 "systemctl is-active log.timer")" == active ]] || { HINT="log.timer no está activo"; return 1; }
  on node2 "systemctl show log.timer -p TimersCalendar" | grep -Eq 'OnCalendar=\*-\*-\* \*:00:00 ' || { HINT="log.timer debe quedar cada hora (OnCalendar=hourly)"; return 1; }
  on node2 "systemctl show log.timer -p Persistent" | grep -q 'Persistent=yes' || { HINT="log.timer necesita Persistent=true"; return 1; }
  on node2 "journalctl -q --no-pager | grep -qF 'RHCSA Practice Exam 1 Complete!'" || { HINT="el mensaje no aparece en el journal (¿se ejecutó alguna vez?)"; return 1; }
}

echo "${B}Examen 3 — Mock Exam 1 (Udemy) — corrección${E}"
prepare_nodes
task  1 20 node1 "Red estática .50, gw .1, DNS 8.8.8.8, hostname"   t01
task  2 12 node1 "Repositorios https://repo.example.com"            t02
task  3 14 node1 "Apache en el puerto 85"                           t03
task  4 16 node1 "Usuarios harry, natasha, sarah, bruce y grupos"   t04
task  5 12 node1 "/groups/admins (SGID) y /groups/users (sticky)"   t05
task  6 16 node1 "Autofs /homes/remote con timeout 60 s"            t06
task  7  8 node1 "Cron de bruce a las 00:45"                        t07
task  8 12 node1 "Permisos y ACL de /var/tmp/fstab"                 t08
task  9  8 node1 "NTP con time.google.com"                          t09
task 10 10 node1 "Archivos de /etc en /find/largefiles"             t10
task 11  8 node1 "Quitar rhgb quiet del arranque"                   t11
task 12  8 node1 "Archivo /root/backup.tar.gz de /var/tmp"          t12
task 13  8 node1 "umask de bruce"                                   t13
task 14  8 node1 "Vencimiento 30 días y largo mínimo 9"             t14
task 15 10 node1 "sudo para jane y admins sin contraseña"           t15
task 16 12 node1 "Script de login de jane"                          t16
task 17 20 node2 "Contraseña de root reseteada (rootpass)"          t17
task 18 16 node2 "vgstore (PE 8 MiB) / lvdata en /mnt/data"         t18
task 19 12 node2 "Swap de 512 MB en el disco secundario"            t19
task 20 14 node2 "lvdata a 85 extents con vgextend"                 t20
task 21  8 node2 "Perfil tuned recomendado"                         t21
task 22  8 node2 "Flatpak: remotos flathub y rhel"                  t22
task 23 10 node2 "Booleano SELinux y journal persistente"           t23
task 24 12 node2 "SSH con clave a natasha@node1 y scp"              t24
task 25a 8 node2 "Trabajo at de russ (21:30)"                       t25a
task 25b 10 node2 "log.sh + log.service + log.timer cada hora"      t25b
summary
