# Examen 3 — Soluciones de referencia para el Mock Exam 1

Ejecutá los comandos como root en el nodo indicado, salvo donde se especifique otro usuario.

## Node1

### 1. Red estática y hostname

Desde la consola, identificá la interfaz y el perfil de NetworkManager que usan DHCP.

```bash
ip -br -4 addr
ip -4 route
nmcli -f NAME,DEVICE connection show --active
iface=$(ip -4 route show default | awk 'NR == 1 {print $5}')
profile=$(nmcli --escape no -g GENERAL.CONNECTION device show "$iface")
nmcli connection modify "$profile" \
  ipv4.method manual ipv4.addresses 172.25.250.50/24 \
  ipv4.gateway 172.25.250.1 ipv4.dns 8.8.8.8 \
  ipv4.dns-search example.local ipv4.ignore-auto-dns yes \
  ipv6.ignore-auto-dns yes connection.autoconnect yes
hostnamectl set-hostname rhel-node1.example.com
nmcli connection up "$profile"
ip -br -4 addr
ip -4 route
cat /etc/resolv.conf
```

### 2. Repositorios HTTPS

La CA del lab ya está instalada. En este ejemplo se usa la opción permitida `gpgcheck=0` para los paquetes y se conserva la validación del certificado HTTPS.

```bash
cat > /etc/yum.repos.d/mock-lab.repo <<'REPO'
[mock-baseos]
name=Mock Lab BaseOS
baseurl=https://repo.example.com/rhel9_10/BaseOS
enabled=1
gpgcheck=0

[mock-appstream]
name=Mock Lab AppStream
baseurl=https://repo.example.com/rhel9_10/AppStream
enabled=1
gpgcheck=0
REPO
dnf makecache --refresh
dnf repolist
```

### 3. Apache en el puerto 85

```bash
dnf install -y httpd firewalld policycoreutils-python-utils
sed -i -E 's/^Listen[[:space:]]+(80|82)([[:space:]]*)$/Listen 85/' /etc/httpd/conf/httpd.conf
printf '%s\n' 'Welcome to the Apache Web Server!' > /var/www/html/index.html
restorecon -v /var/www/html/index.html
semanage port -a -t http_port_t -p tcp 85 ||
  semanage port -m -t http_port_t -p tcp 85
httpd -t
systemctl enable --now firewalld
firewall-cmd --permanent --add-port=85/tcp
firewall-cmd --reload
systemctl enable httpd
systemctl restart httpd
curl -fsS http://127.0.0.1:85/
```

Desde el host del lab, comprobá el acceso con `curl -fsS http://172.25.250.50:85/`.

### 4. Usuarios y grupos

```bash
groupadd -g 3500 admins
getent group users >/dev/null || groupadd users
useradd -m -u 3455 -g admins -G users harry
useradd -m -u 3456 -G admins,users natasha
useradd -m -s /sbin/nologin sarah
useradd -m -G admins bruce
printf '%s\n' 'harry:password' 'natasha:password' 'sarah:password' 'bruce:password' |
  chpasswd
for user in harry natasha sarah bruce; do id "$user"; done
getent passwd sarah bruce
```

### 5. Directorios compartidos

```bash
install -d -o root -g admins -m 2770 /groups/admins
install -d -o root -g users -m 1770 /groups/users
stat -c '%U %G %a %n' /groups/admins /groups/users
```

SGID hace que el contenido nuevo de `/groups/admins` herede el grupo `admins`. El sticky bit en `/groups/users` restringe el borrado de entradas al dueño de cada archivo y a root, que también es dueño del directorio.

### 6. Autofs para los homes remotos

```bash
dnf install -y autofs nfs-utils
cat > /etc/auto.master.d/mock-homes.autofs <<'MASTER'
/homes/remote /etc/auto.mock-homes --timeout=60
MASTER
cat > /etc/auto.mock-homes <<'MAP'
* -fstype=nfs,rw server.example.com:/exports/home/&
MAP
systemctl enable autofs
systemctl restart autofs
ls -l /homes/remote/{john,mary}/file1.txt
findmnt /homes/remote/john
findmnt /homes/remote/mary
```

### 7. Cron de bruce

```bash
dnf install -y cronie
systemctl enable --now crond
{
  crontab -u bruce -l 2>/dev/null
  printf '%s\n' '45 0 * * * echo "EX200 Practice Test!"'
} | crontab -u bruce -
crontab -u bruce -l
```

### 8. Copia de fstab con ACL

```bash
dnf install -y acl
install -o root -g admins -m 0664 /etc/fstab /var/tmp/fstab
setfacl -b /var/tmp/fstab
setfacl -m u:harry:rw-,u:bruce:r--,u:natasha:---,g::rw-,m::rw-,o::r-- /var/tmp/fstab
getfacl /var/tmp/fstab
```

### 9. NTP con time.google.com

Quitá las fuentes anteriores del archivo principal, incluida la importación de fuentes aprendidas por DHCP, y agregá la fuente de la consigna. [Documentación de chrony en RHEL 10](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/configuring_time_synchronization/using-chrony)

```bash
sed -i -E '/^[[:space:]]*(pool|server|peer|refclock|sourcedir)[[:space:]]/d' /etc/chrony.conf
printf '%s\n' 'server time.google.com iburst' >> /etc/chrony.conf
systemctl enable chronyd
systemctl restart chronyd
chronyc waitsync 30 0 0 2
chronyc -N sources -v
chronyc tracking
```

### 10. Copia de archivos por tamaño

Usá límites estrictos en bytes para expresar 900 × 1024 y 5 × 1024² sin el redondeo de `find -size` por bloques. Las rutas relativas permiten conservar archivos de directorios distintos con el mismo nombre.

```bash
mkdir -p /find/largefiles
(
  cd /etc || exit 1
  find . -type f -size +921600c -size -5242880c \
    -exec cp -a --parents -t /find/largefiles/ -- {} +
)
```

### 11. Mensajes de arranque

```bash
grubby --update-kernel=ALL --remove-args='rhgb quiet'
grubby --info=ALL | grep '^args='
```

Después de reiniciar, comprobá con `cat /proc/cmdline` que no aparezcan `rhgb` ni `quiet`.

### 12. Archivo comprimido de /var/tmp

```bash
tar -C / -czf /root/backup.tar.gz var/tmp
tar -tzf /root/backup.tar.gz
```

### 13. Permisos predeterminados de bruce

```bash
runuser -u bruce -- bash -s <<'BASH'
for file in "$HOME/.bashrc" "$HOME/.bash_profile"; do
  printf '\numask 0277\n' >> "$file"
done
BASH
runuser -l bruce -c 'umask'
```

Con `0277`, los modos iniciales `0666` y `0777` quedan en `0400` y `0500`, respectivamente.

### 14. Política de contraseñas para cuentas nuevas

Hacé esta tarea después de asignar las contraseñas de Q4.

```bash
sed -i -E '/^[[:space:]]*PASS_MAX_DAYS[[:space:]]/d' /etc/login.defs
printf '\nPASS_MAX_DAYS 30\n' >> /etc/login.defs

sed -i -E '/^[[:space:]]*((minlen|dcredit|ucredit|lcredit|ocredit)[[:space:]]*=|enforce_for_root([[:space:]]|$))/d' \
  /etc/security/pwquality.conf
cat >> /etc/security/pwquality.conf <<'QUALITY'

minlen = 9
dcredit = 0
ucredit = 0
lcredit = 0
ocredit = 0
enforce_for_root
QUALITY
grep -H 'pam_pwquality.so' /etc/pam.d/{system-auth,password-auth}
```

`useradd` toma los 30 días de `login.defs` para cuentas nuevas. PAM aplica la longitud mínima al establecer la contraseña. En Q15 podés verificar la antigüedad con `chage -l jane`. [Documentación de PAM en RHEL 10](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/configuring_authentication_and_authorization_in_rhel/configuring-user-authentication-using-authselect)

### 15. Sudo para jane y admins

```bash
useradd -m jane
passwd jane
install -m 0440 /dev/stdin /etc/sudoers.d/mock-exam <<'SUDOERS'
jane ALL=(ALL:ALL) ALL
%admins ALL=(ALL:ALL) NOPASSWD: ALL
SUDOERS
visudo -c
sudo -l -U jane
sudo -l -U harry
```

En `passwd jane`, elegí una contraseña que cumpla la política de Q14.

### 16. Script de inicio de sesión de jane

El archivo `/etc/passwd` ya se puede leer como jane en el lab.

```bash
runuser -u jane -- bash -s <<'BASH'
cat > "$HOME/search_bash.sh" <<'SCRIPT'
#!/bin/bash
grep -F bash /etc/passwd > "$HOME/bash-users.txt"
SCRIPT
chmod 0700 "$HOME/search_bash.sh"
printf '\n"$HOME/search_bash.sh"\n' >> "$HOME/.bash_profile"
BASH
su - jane -c 'diff -u <(grep -F bash /etc/passwd) ~/bash-users.txt'
```

## Node2

### 17. Restablecer la contraseña de root

1. Reiniciá node2 y pulsá `e` sobre la entrada de arranque en GRUB.
2. Agregá `rd.break` al final de la línea que empieza con `linux`. Si usás la consola serie, poné `console=ttyS0,115200n8` después de `console=tty0` para ver el shell de emergencia en esa consola.
3. Arrancá con `Ctrl+X`. En el shell de emergencia, ejecutá lo siguiente y escribí `rootpass` cuando `passwd` lo pida. [Procedimiento de recuperación de Red Hat](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_basic_system_settings/managing-users-and-groups_configuring-basic-system-settings)

```bash
mount -o remount,rw /sysroot
chroot /sysroot
passwd root
touch /.autorelabel
exit
exit
```

Esperá a que termine el reetiquetado de SELinux. Si node2 todavía necesita repositorios para instalar los paquetes de las siguientes tareas, configurá en node2 los mismos repositorios de Q2.

### 18. vgstore y lvdata de 50 extents

Confirmá que `/dev/vdc` sea el disco vacío de 5 GiB. Las tres particiones de Q18–Q20 comparten la misma tabla GPT.

```bash
lsblk -f
parted -s /dev/vdc mklabel gpt
parted -s /dev/vdc mkpart vgstore-pv1 1MiB 513MiB
parted -s /dev/vdc set 1 lvm on
udevadm settle
pvcreate /dev/vdc1
vgcreate -s 8M vgstore /dev/vdc1
lvcreate -n lvdata -l 50 vgstore
mkfs.ext4 /dev/vgstore/lvdata
mkdir -p /mnt/data
printf 'UUID=%s /mnt/data ext4 defaults 0 2\n' \
  "$(blkid -s UUID -o value /dev/vgstore/lvdata)" >> /etc/fstab
systemctl daemon-reload
mount /mnt/data
vgs -o vg_name,vg_extent_size vgstore
lvs --segments -o lv_name,seg_size_pe vgstore/lvdata
findmnt /mnt/data
```

### 19. Swap persistente de 512 MiB

```bash
parted -s /dev/vdc mkpart mock-swap linux-swap 513MiB 1025MiB
udevadm settle
mkswap /dev/vdc2
printf 'UUID=%s none swap defaults 0 0\n' \
  "$(blkid -s UUID -o value /dev/vdc2)" >> /etc/fstab
systemctl daemon-reload
swapon /dev/vdc2
swapon --show
```

### 20. Ampliar lvdata a 85 extents

```bash
parted -s /dev/vdc mkpart vgstore-pv2 1025MiB 1537MiB
parted -s /dev/vdc set 3 lvm on
udevadm settle
pvcreate /dev/vdc3
vgextend vgstore /dev/vdc3
lvextend -r -l 85 /dev/vgstore/lvdata /dev/vdc3
lvs --segments -o lv_name,seg_size_pe,devices vgstore/lvdata
df -h /mnt/data
```

### 21. Perfil recomendado de tuned

```bash
dnf install -y tuned
systemctl enable --now tuned
tuned-adm profile "$(tuned-adm recommend)"
tuned-adm active
```

### 22. Remotos Flatpak de sistema

```bash
dnf install -y flatpak
flatpak remote-add --system --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak remote-add --system --if-not-exists rhel https://flatpaks.redhat.io/rhel.flatpakrepo
flatpak remotes --system --columns=name,url
```

Esta solución cubre la sección RHCSA 10 que corrige el lab.

### 23. Booleano SELinux y journal persistente

```bash
setsebool -P httpd_can_network_connect on
getsebool httpd_can_network_connect
install -d /etc/systemd/journald.conf.d /var/log/journal
cat > /etc/systemd/journald.conf.d/persistent.conf <<'JOURNALD'
[Journal]
Storage=persistent
JOURNALD
systemd-tmpfiles --create --prefix=/var/log/journal
systemctl restart systemd-journald
journalctl --flush
journalctl --list-boots
```

### 24. SSH de root en Node2 a natasha en Node1

```bash
dnf install -y openssh-clients
install -d -m 0700 /root/.ssh
test -f /root/.ssh/id_ed25519 ||
  ssh-keygen -t ed25519 -N '' -f /root/.ssh/id_ed25519
ssh-copy-id -i /root/.ssh/id_ed25519.pub natasha@rhel-node1.example.com
ssh -o BatchMode=yes natasha@rhel-node1.example.com true
scp -o BatchMode=yes /etc/fstab natasha@rhel-node1.example.com:fstab
ssh -o BatchMode=yes natasha@rhel-node1.example.com 'chmod 0600 ~/fstab && stat -c "%U %a" ~/fstab'
```

Confirmá la huella de Node1 en la primera conexión. `ssh-copy-id` pide la contraseña de natasha de Q4. La copia queda en `/home/natasha/fstab`.

### 25. Trabajo at y timer de systemd

Antes de las 21:30 en la hora local de node2, programá el trabajo único de russ.

```bash
dnf install -y at
systemctl enable --now atd
date
runuser -u russ -- at 21:30 <<'AT'
printf '%s\n' 'EX200 Mock Practice 1 Complete!' >> /home/russ/practice.log
AT
runuser -u russ -- atq
```

Creá el script, el servicio y el timer de calendario persistente. Si se perdió alguna ejecución mientras el timer estaba inactivo, systemd dispara el servicio al reactivarlo. [Manual de systemd.timer](https://www.freedesktop.org/software/systemd/man/259/systemd.timer.html)

```bash
cat > /usr/local/bin/log.sh <<'SCRIPT'
#!/bin/bash
/usr/bin/logger -t rhcsa-practice 'RHCSA Practice Exam 1 Complete!'
SCRIPT
chmod 0755 /usr/local/bin/log.sh
restorecon -v /usr/local/bin/log.sh

cat > /etc/systemd/system/log.service <<'UNIT'
[Unit]
Description=Registra la finalización del examen de práctica

[Service]
Type=oneshot
ExecStart=/usr/local/bin/log.sh
UNIT

cat > /etc/systemd/system/log.timer <<'UNIT'
[Unit]
Description=Registra cada minuto la finalización del examen de práctica

[Timer]
OnCalendar=*-*-* *:*:00
Persistent=true
AccuracySec=1s
Unit=log.service

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now log.timer
systemctl list-timers log.timer
journalctl -t rhcsa-practice -f
```

Cuando veas el mensaje en dos ejecuciones sucesivas, salí de `journalctl` con `Ctrl+C` y cambiá la frecuencia a una vez por hora.

```bash
sed -i -e 's/^OnCalendar=.*/OnCalendar=hourly/' \
  -e 's/Registra cada minuto/Registra cada hora/' /etc/systemd/system/log.timer
systemctl daemon-reload
systemctl restart log.timer
systemctl list-timers log.timer
```
