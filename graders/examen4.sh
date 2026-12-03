#!/usr/bin/env bash
# Evaluador del examen 4 (temas del Mock Exam 1 con valores propios)
# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
PW="atenea"
SSH_U=(-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5)

# ------------------------------- node1 -------------------------------
t01() {
  net_ok node1 "$NODE1_IP" "node1.${DOMAIN}" || return 1
  on node1 "grep -Eq '^search\s.*\blab\.example\.com\b' /etc/resolv.conf" || { HINT="falta el dominio de búsqueda lab.example.com"; return 1; }
}
t02() { repos_ok node1; }
t03() {
  curl -s --max-time 5 "http://${NODE1_IP}:85/" | grep -q RHCSA-WEB-85-OK || { HINT="http://node1:85/ no devuelve RHCSA-WEB-85-OK (¿semanage port / firewall?)"; return 1; }
  [[ "$(on node1 'systemctl is-enabled httpd')" == enabled ]] || { HINT="httpd no habilitado al arranque"; return 1; }
  [[ "$(on node1 getenforce)" == Enforcing ]] || { HINT="SELinux debe quedar en Enforcing"; return 1; }
}
t04() {
  [[ "$(on node1 "getent group finance" | cut -d: -f3)" == 5000 ]] || { HINT="finance debe tener GID 5000"; return 1; }
  [[ "$(on node1 'id -u russ')" == 5001 ]] || { HINT="russ debe tener UID 5001"; return 1; }
  [[ "$(on node1 'id -gn russ')" == finance ]] || { HINT="el grupo primario de russ debe ser finance"; return 1; }
  on node1 "id -nG kate" | grep -qw finance || { HINT="kate no está en finance"; return 1; }
  on node1 "getent passwd bob" | grep -Eq ':(/usr)?/sbin/nologin$|:/bin/false$' || { HINT="bob no debe tener shell interactiva"; return 1; }
  pw_ok node1 russ "$PW" && pw_ok node1 kate "$PW" && pw_ok node1 bob "$PW"
}
t05() { [[ "$(on node1 "stat -c '%G %a' /srv/finance")" == "finance 3770" ]] || { HINT="se espera grupo finance, rwx propietario/grupo, SGID y sticky, nada para otros"; return 1; }; }
t06() {
  on node1 "systemctl is-enabled autofs" | grep -q enabled || { HINT="autofs no habilitado"; return 1; }
  on node1 "test -f /homes/remote/info.txt" || { HINT="/homes/remote no monta classroom:/exports/share"; return 1; }
  on node1 "findmnt -n -o SOURCE /homes/remote" | grep -Eq "classroom|${CLASSROOM_IP}" || { HINT="/homes/remote no viene de classroom"; return 1; }
  on node1 "touch /homes/remote/.lab-rw && rm -f /homes/remote/.lab-rw" || { HINT="/homes/remote no es de lectura/escritura"; return 1; }
  on node1 "grep -hsE '^\s*/homes\s' /etc/auto.master /etc/auto.master.d/*.autofs" \
    | grep -Eq -- '(--)?timeout[= ]+60\b' || { HINT="falta --timeout=60 en la línea de /homes del auto.master"; return 1; }
}
t07() { on node1 "crontab -l -u kate" | grep -Eq '^\s*30\s+12\s+\*\s+\*\s+\*\s+.*logger.*EX200 mock3' || { HINT="línea de cron de kate incorrecta"; return 1; }; }
t08() {
  local acl
  [[ "$(on node1 "stat -c '%U %G' /var/tmp/fstab")" == "root root" ]] || { HINT="/var/tmp/fstab debe existir con dueño root:root"; return 1; }
  acl=$(on node1 "getfacl -cp /var/tmp/fstab")
  grep -qx 'user:russ:rw-' <<<"$acl" || { HINT="russ debe tener rw por ACL"; return 1; }
  grep -qx 'user:kate:---' <<<"$acl" || { HINT="kate no debe tener permisos (ACL ---)"; return 1; }
  grep -qx 'other::r--'    <<<"$acl" || { HINT="otros deben tener solo lectura"; return 1; }
  on node1 "su - russ -c 'test -w /var/tmp/fstab'" >/dev/null || { HINT="russ no puede escribir en /var/tmp/fstab"; return 1; }
}
t09() { chrony_ok node1; }
t10() {
  # Se exigen los archivos que ya estaban en base (ctime anterior a la instalación del nodo);
  # los que aparecen al instalar paquetes durante el examen se toleran. Copia plana o con rutas.
  local r
  r=$(on node1 bash -s <<'EOF'
export LC_ALL=C; T=$'\t'
d=/root/sizefiles
[ -d "$d" ] || { echo "NODIR"; exit; }
# Fin de la instalación: mtime (no ctime: un relabel de SELinux lo cambia) del kickstart guardado
cut=$(stat -c %Y /root/anaconda-ks.cfg 2>/dev/null) || { echo "NOINV"; exit; }
exp=$(find /usr/share/doc -type f -size +30k -size -50k -print | while IFS= read -r f; do
        t=$(rpm -qf --qf '%{INSTALLTIME}\n' -- "$f" 2>/dev/null | head -1)
        [ -n "$t" ] && [ "$t" -le "$cut" ] 2>/dev/null && basename -- "$f"
      done | sort -u)
src=$(find /usr/share/doc -type f -size +30k -size -50k -printf '%f\t%Ts\n' | sort -u)
got=$(find "$d" -type f -printf '%f\n' | sort -u)
gotm=$(find "$d" -type f -printf '%f\t%Ts\n' | sort -u)
miss=$(comm -23 <(echo "$exp") <(echo "$got") | grep -c .)
names=$(echo "$src" | cut -d"$T" -f1 | sort -u)
extra=$(comm -13 <(echo "$names") <(echo "$got") | grep -c .)
badm=$(comm -13 <(echo "$src") <(echo "$gotm") | cut -d"$T" -f1 | sort -u | comm -12 - <(echo "$names") | grep -c .)
echo "$miss $extra $badm $(echo "$exp" | grep -c .)"
EOF
)
  [[ "$r" != NODIR && -n "$r" ]] || { HINT="/root/sizefiles no existe"; return 1; }
  [[ "$r" != NOINV ]] || { HINT="ERROR DEL EVALUADOR: no hay /root/anaconda-ks.cfg para armar el inventario base"; return 1; }
  local miss extra badm nexp; read -r miss extra badm nexp <<<"$r"
  (( nexp >= 20 )) || { HINT="ERROR DEL EVALUADOR: inventario base de /usr/share/doc con solo $nexp archivos"; return 1; }
  (( miss == 0 ))  || { HINT="faltan $miss de $nexp archivos de /usr/share/doc entre 30k y 50k"; return 1; }
  (( extra == 0 )) || { HINT="hay $extra archivos en /root/sizefiles que no cumplen el criterio"; return 1; }
  (( badm == 0 ))  || { HINT="$badm archivos no conservan la fecha original (¿cp -a / cp -p?)"; return 1; }
}
t11() {
  [[ "$(on node1 "grep -c crashkernel /proc/cmdline")" == 0 ]] || { HINT="crashkernel sigue en /proc/cmdline $AFTER_BOOT"; return 1; }
  [[ "$(on node1 "grubby --info=ALL | grep '^args=' | grep -c crashkernel")" == 0 ]] \
    || { HINT="algún kernel conserva crashkernel (grubby --update-kernel=ALL --remove-args=crashkernel)"; return 1; }
}
t12() { on node1 "tar -tzf /root/log-backup.tar.gz | grep -q '^var/log/'" || { HINT="/root/log-backup.tar.gz no es un tar.gz de /var/log"; return 1; }; }
t13() {
  [[ "$(on node1 "awk '\$1==\"PASS_MAX_DAYS\"{v=\$2} END{print v}' /etc/login.defs")" == 60 ]] || { HINT="PASS_MAX_DAYS debe ser 60"; return 1; }
  [[ "$(on node1 "awk '\$1==\"PASS_MIN_LEN\"{v=\$2} END{print v}' /etc/login.defs")" == 9 ]] || { HINT="PASS_MIN_LEN debe ser 9"; return 1; }
}
t14() {
  local r k
  r=$(on node1 "sudo -l -U russ")
  grep -Eq '\)\s+(PASSWD:\s+)?ALL\s*$' <<<"$r" || { HINT="russ debe poder ejecutar cualquier comando con sudo"; return 1; }
  on node1 "cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null" \
    | grep -Eq '^\s*%finance\s.*NOPASSWD:\s*/usr/bin/systemctl\s*$' \
    || { HINT="falta una regla para el grupo %finance: NOPASSWD: /usr/bin/systemctl"; return 1; }
  k=$(on node1 "sudo -l -U kate")
  grep -q 'NOPASSWD:.*/usr/bin/systemctl' <<<"$k" || { HINT="finance (kate) debe usar /usr/bin/systemctl sin contraseña"; return 1; }
  grep -E 'NOPASSWD:' <<<"$k" | grep -Ev 'NOPASSWD:\s*/usr/bin/systemctl\s*$' | grep -q . \
    && { HINT="finance solo debe tener /usr/bin/systemctl sin contraseña"; return 1; }
  grep -Eq '\)\s+(NOPASSWD:\s+|PASSWD:\s+)?ALL\s*$' <<<"$k" && { HINT="finance no debe tener sudo total"; return 1; }
  return 0
}
t15() {
  on node1 "su - kate -c true 2>&1" | grep -qx 'Bienvenida al EX200' || { HINT="kate no ve la línea 'Bienvenida al EX200' al iniciar sesión"; return 1; }
  local u
  for u in russ jacques; do
    on node1 "su - $u -c true 2>&1" | grep -q 'Bienvenida al EX200' && { HINT="el mensaje no debe aparecer para otros usuarios ($u lo ve)"; return 1; }
  done
  return 0
}
t16() {
  on node1 "su - russ -c 'ssh ${SSH_U[*]} node2 true'" >/dev/null 2>&1 || { HINT="russ@node1 no entra por SSH a node2 sin contraseña"; return 1; }
  [[ "$(on node2 "stat -c %U /home/russ/hosts-node1")" == russ ]] || { HINT="falta /home/russ/hosts-node1 en node2 (copiado por russ con scp)"; return 1; }
  [[ "$(on node2 "sha256sum < /home/russ/hosts-node1")" == "$(on node1 "sha256sum < /etc/hosts")" ]] \
    || { HINT="hosts-node1 no es una copia de /etc/hosts de node1"; return 1; }
}
t17() {
  local q id
  on node1 "systemctl is-enabled atd" | grep -q enabled || { HINT="atd no habilitado (el trabajo no correría)"; return 1; }
  local start want line when
  start=$( [[ -f "${DATA_DIR}/current" ]] && cut -d' ' -f2 "${DATA_DIR}/current" )
  # "mañana" depende de cuándo se programó: el día siguiente al inicio o al de hoy (si el examen cruzó la medianoche)
  local want2
  # Fechas en la zona horaria del nodo (el host puede estar en UTC)
  want=$(on node1 "date -d \"\$(date -d @${start:-$(date +%s)} +%F) +1 day\" +%F")
  want2=$(on node1 "date -d tomorrow +%F")
  q=$(on node1 "su - kate -c atq 2>/dev/null" | grep -E '^[0-9]+\s' | grep -w kate)
  [[ -n "$q" ]] || { HINT="kate no tiene trabajos at pendientes (si ya pasó la hora de ejecución, no se puede verificar)"; return 1; }
  while IFS= read -r line; do
    id=$(awk '{print $1}' <<<"$line")
    when=$(awk '{print $2, $3, $4, $5, $6}' <<<"$line")
    case "$(date -d "$when" '+%F %T' 2>/dev/null)" in "$want 09:00:00"|"$want2 09:00:00") ;; *) continue ;; esac
    on node1 "su - kate -c 'at -c $id' 2>/dev/null" | grep -q '/usr/bin/date' && return 0
  done <<<"$q"
  HINT="ningún trabajo at de kate ejecuta /usr/bin/date el $want a las 09:00"; return 1
}
t18() {
  on node1 "getsebool httpd_enable_homedirs" | grep -q -- '--> on' || { HINT="httpd_enable_homedirs está off $AFTER_BOOT (¿setsebool -P?)"; return 1; }
  on node1 "semanage boolean -l -C" | grep -q '^httpd_enable_homedirs' || { HINT="el booleano no es persistente (falta -P)"; return 1; }
}
t19() {
  on node1 "rpm -q flatpak" >/dev/null || { HINT="flatpak no instalado"; return 1; }
  on node1 "su - kate -c 'flatpak remotes --user --columns=name' 2>/dev/null" | grep -qx flathub || { HINT="kate no tiene el remoto flathub a nivel usuario"; return 1; }
}

# ------------------------------- node2 -------------------------------
t20() {
  pw_ok node2 root "$PW" || return 1
  on node2 "ls -Z /etc/shadow" | grep -q shadow_t || { HINT="/etc/shadow sin contexto shadow_t (¿/.autorelabel?)"; return 1; }
}
t21() { repos_ok node2; }
t22() {
  local e s fs psz pv
  vg_on_vdc node2 myvg || { HINT="myvg no tiene un PV en una partición de /dev/vdc (¿vgextend?)"; return 1; }
  pv=$(on node2 "pvs --noheadings -o pv_name,vg_name" | awk '$2=="myvg" && $1 ~ /vdc[0-9]+$/ {print $1; exit}')
  psz=$(on node2 "lsblk -bndo SIZE $pv" | awk '{print int($1/1048576)}')
  in_range "$psz" 500 530 || { HINT="la partición $pv mide ${psz:-?} MiB (se pide 512)"; return 1; }
  e=$(lv_extents node2 myvg/vo)
  [[ "$e" == 85 ]] || { HINT="myvg/vo tiene ${e:-?} extents (se piden exactamente 85)"; return 1; }
  on node2 "findmnt -n /reports >/dev/null && test -f /reports/data.txt && \
    [ \"\$(sha256sum /reports/blob.bin | cut -d' ' -f1)\" = \"\$(cat /root/.rhcsa-blob.sha256)\" ]" \
    || { HINT="/reports no está montado o se perdieron datos"; return 1; }
  s=$(lv_size_mib node2 myvg/vo)
  fs=$(on node2 "df -m --output=size /reports | tail -1" | tr -d ' ')
  fs_grown "$fs" "$s" || { HINT="el sistema de archivos no se agrandó (¿resize2fs / lvextend -r?)"; return 1; }
}
t23() {
  vg_on_vdc node2 datavg || { HINT="datavg debe estar en una partición nueva de /dev/vdc"; return 1; }
  [[ "$(on node2 "vgs --noheadings --units m --nosuffix -o vg_extent_size datavg" | tr -d ' ')" == 16.00 ]] || { HINT="datavg debe tener PE de 16 MiB"; return 1; }
  [[ "$(lv_extents node2 datavg/datalv)" == 20 ]] || { HINT="datalv debe tener 20 extents"; return 1; }
  [[ "$(on node2 "findmnt -n -o FSTYPE /mnt/data")" == ext4 ]] || { HINT="/mnt/data no está montado como ext4 $AFTER_BOOT"; return 1; }
  local dev; dev=$(on node2 "readlink -f /dev/datavg/datalv")
  [[ -n "$dev" && "$(on node2 "readlink -f \$(findmnt -n -o SOURCE /mnt/data)")" == "$dev" ]] || { HINT="lo montado en /mnt/data no es datavg/datalv"; return 1; }
  [[ "$(on node2 "readlink -f \$(findmnt -sn --evaluate -o SOURCE /mnt/data)")" == "$dev" ]] || { HINT="la entrada de /etc/fstab para /mnt/data no apunta a datalv"; return 1; }
}
t24() {
  local out sz; out=$(on node2 "swapon --show=NAME,SIZE --bytes --noheadings")
  grep -q '/dev/vdc' <<<"$out" || { HINT="no hay swap activa en /dev/vdc $AFTER_BOOT"; return 1; }
  sz=$(awk '/\/dev\/vdc/ {print int($2/1048576)}' <<<"$out" | head -1)
  in_range "$sz" 480 540 || { HINT="la swap nueva mide ${sz} MiB (se pide 512)"; return 1; }
  [[ $(wc -l <<<"$out") -ge 2 ]] || { HINT="la swap original dejó de estar activa"; return 1; }
  on node2 "findmnt -sn -t swap -o SOURCE | wc -l" | awk '{exit !($1>=2)}' || { HINT="la swap nueva no está en /etc/fstab"; return 1; }
}
t25() {
  local a r
  a=$(on node2 "tuned-adm active" | awk -F': ' '{print $2}')
  r=$(on node2 "tuned-adm recommend")
  [[ -n "$a" && "$a" == "$r" ]] || { HINT="perfil activo '$a', recomendado '$r'"; return 1; }
}
t26() { on node2 'ls /var/log/journal/$(cat /etc/machine-id)/system.journal' >/dev/null || { HINT="el journal no es persistente"; return 1; }; }
t27() {
  timer_ok node2 backup "01:00:00" || return 1
  on node2 "systemctl show backup.timer -p TimersCalendar" | grep -Eq 'OnCalendar=\*-\*-\* 01:00:00 ' \
    || { HINT="backup.timer debe ser diario a la 01:00 (OnCalendar=*-*-* 01:00:00)"; return 1; }
  [[ "$(on node2 "systemctl show backup.timer -p Triggers --value")" == backup.service ]] || { HINT="backup.timer debe activar backup.service"; return 1; }
  on node2 "systemctl show backup.timer -p Persistent" | grep -q 'Persistent=yes' || { HINT="backup.timer necesita Persistent=true"; return 1; }
  on node2 bash -s >/dev/null <<'EOF' || { HINT="backup.service no genera un tar de /etc en /root"; return 1; }
touch /run/.lab-ref; sleep 1
systemctl start backup.service || exit 1
while IFS= read -r -d '' f; do
  l=$(tar -tf "$f" 2>/dev/null) || continue
  grep -Eq '^/?etc/' <<<"$l" && exit 0
done < <(find /root -maxdepth 1 -type f -newer /run/.lab-ref -print0)
exit 1
EOF
}

echo "${B}Examen 4 — corrección${E}"
prepare_nodes
task  1 20 node1 "Red, hostname, gateway, DNS y dominio de búsqueda" t01
task  2 10 node1 "Repositorios BaseOS/AppStream"                    t02
task  3 16 node1 "httpd en el puerto 85"                            t03
task  4 14 node1 "Grupo finance y usuarios russ, kate, bob"         t04
task  5  8 node1 "Directorio /srv/finance (SGID + sticky)"          t05
task  6 16 node1 "Autofs indirecto /homes/remote con timeout 60"    t06
task  7  8 node1 "Cron de kate"                                     t07
task  8 12 node1 "ACL en /var/tmp/fstab"                            t08
task  9  8 node1 "Cliente NTP hacia classroom"                      t09
task 10 10 node1 "Archivos 30k-50k en /root/sizefiles"              t10
task 11  8 node1 "Quitar crashkernel de los kernels"                t11
task 12  6 node1 "Archivo /root/log-backup.tar.gz"                  t12
task 13  6 node1 "PASS_MAX_DAYS 60 y PASS_MIN_LEN 9"                t13
task 14 10 node1 "sudo para russ y finance"                         t14
task 15  8 node1 "Mensaje al iniciar sesión de kate"                t15
task 16 12 node1 "SSH sin contraseña y scp de russ a node2"         t16
task 17  6 node1 "Trabajo at de kate"                               t17
task 18  6 node1 "Booleano httpd_enable_homedirs persistente"       t18
task 19  8 node1 "Flatpak flathub a nivel usuario para kate"        t19
task 20 24 node2 "Contraseña de root reseteada"                     t20
task 21  8 node2 "Repositorios en node2"                            t21
task 22 18 node2 "vgextend de myvg y vo en 85 extents"              t22
task 23 18 node2 "datavg (PE 16 MiB) / datalv (20 PE) en /mnt/data" t23
task 24 12 node2 "Swap adicional de 512 MiB en vdc"                 t24
task 25  8 node2 "Perfil tuned recomendado"                         t25
task 26 10 node2 "Journal persistente"                              t26
task 27 10 node2 "Timer backup diario con Persistent=true"          t27
summary
