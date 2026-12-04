# Examen 3 — Guía de comandos para el Mock Exam 1

Tené a mano el [enunciado del examen](../examenes/examen3.md). Ejecutá los bloques uno por uno como root en el nodo indicado, salvo donde se especifique otro usuario. Si un comando falla, revisá el error antes de seguir con esa pregunta.

Los ejemplos llevan los valores del Mock Exam 1. En Vim, usá `i` para editar y `Esc` seguido de `:wq` para guardar.

## Inicio en el host del laboratorio

Para un intento nuevo, `lab start` restaura el snapshot `base` de ambas VMs y borra el progreso de cualquier intento anterior. Si ya tenés un intento en curso, consultá `sudo lab status` y retomá desde la consola.

```bash
sudo lab start examen3
sudo lab status
sudo lab console node1
```

Entrá a Node1 como `root` con `redhat` y empezá por Q1. Para volver al host desde una consola, usá `Ctrl+]`. Después, abrí Node2 desde el host con `sudo lab console node2` y empezá por Q17.

| Dónde | Qué correr |
|---|---|
| Node1 | [Q1–Q3](#1-red-estática-y-hostname) · Red, repositorios y Apache |
| Node1 | [Q4–Q8](#4-usuarios-y-grupos) · Usuarios, permisos, autofs, cron y ACL |
| Node1 | [Q9–Q13](#9-ntp-con-timegooglecom) · Chrony, copia por tamaño, GRUB, tar y umask |
| Node1 | [Q14–Q16](#14-política-de-contraseñas-para-cuentas-nuevas) · Contraseñas, sudo y script de login |
| Node2 | [Q17–Q20](#17-restablecer-la-contraseña-de-root) · Recuperación de root, LVM y swap |
| Node2 | [Q21–Q25](#21-perfil-recomendado-de-tuned) · Tuned, Flatpak, SELinux, journal, SSH y tareas programadas |
| Host | [Corrección y cierre](#corrección-y-cierre-en-el-host) |

Hacé Q4 antes de Q14 para poder asignar la contraseña pedida por el examen. Si se acerca la hora de las 21:30 en Node2, adelantá el trabajo `at` de [Q25](#25-trabajo-at-y-timer-de-systemd) apenas hayas recuperado el acceso con Q17 y configurado sus repositorios.

## Node1

### 1. Red estática y hostname

Desde la consola de Node1, identificá el perfil activo de Ethernet que usa DHCP.

```bash
ip addr show
ip route show
nmcli device status
nmcli connection show --active
```

Sustituí `NOMBRE DEL PERFIL` por el nombre de la conexión activa que acabás de ver.

```bash
perfil='NOMBRE DEL PERFIL'
nmcli connection modify "$perfil" \
  ipv4.method manual ipv4.addresses 172.25.250.50/24 \
  ipv4.gateway 172.25.250.1 ipv4.dns 8.8.8.8 \
  ipv4.dns-search example.local ipv4.ignore-auto-dns yes \
  ipv6.ignore-auto-dns yes connection.autoconnect yes
hostnamectl set-hostname rhel-node1.example.com
nmcli connection up "$perfil"
ip addr show
ip route show
cat /etc/resolv.conf
```

### 2. Repositorios HTTPS

Abrí un archivo en `/etc/yum.repos.d/`. La CA del lab ya está instalada y el examen permite `gpgcheck=0`.

```bash
vim /etc/yum.repos.d/mock-lab.repo
```

Guardá este contenido.

```ini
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
```

```bash
dnf repolist
dnf makecache
```

### 3. Apache en el puerto 85

```bash
dnf install -y httpd firewalld policycoreutils-python-utils
vim /etc/httpd/conf/httpd.conf
```

En Vim, reemplazá la directiva `Listen` del archivo principal por `Listen 85`.

```bash
echo 'Welcome to the Apache Web Server!' > /var/www/html/index.html
restorecon -Rv /var/www/html
semanage port -a -t http_port_t -p tcp 85
```

Si `semanage` indica que el puerto ya está definido con otro tipo, ejecutá `semanage port -m -t http_port_t -p tcp 85`. Para Apache, el tipo SELinux es `http_port_t`.

```bash
httpd -t
systemctl enable --now firewalld
firewall-cmd --permanent --add-port=85/tcp
firewall-cmd --reload
systemctl enable --now httpd
systemctl restart httpd
systemctl status httpd
getenforce
curl -fsS http://localhost:85/
```

Desde el host del lab, comprobá el acceso con `curl -fsS http://172.25.250.50:85/`.

### 4. Usuarios y grupos

```bash
groupadd -g 3500 admins
getent group users || groupadd users
useradd -m -u 3455 -g admins -G users harry
useradd -m -u 3456 -G admins,users natasha
useradd -m -s /sbin/nologin sarah
useradd -m -G admins bruce
```

Escribí `password` en cada una de las cuatro cuentas cuando `passwd` lo pida.

```bash
passwd harry
passwd natasha
passwd sarah
passwd bruce
id harry
id natasha
id sarah
id bruce
getent passwd sarah bruce
```

### 5. Directorios compartidos

```bash
mkdir -p /groups/admins /groups/users
chown root:admins /groups/admins
chown root:users /groups/users
chmod 2770 /groups/admins
chmod 1770 /groups/users
ls -ld /groups/admins /groups/users
```

El SGID hace que los archivos nuevos en `/groups/admins` hereden el grupo `admins`. El sticky bit de `/groups/users` limita el borrado al dueño del archivo y a root, que también es dueño del directorio.

### 6. Autofs para los homes remotos

```bash
dnf install -y autofs nfs-utils
vim /etc/auto.master
```

Agregá esta línea al mapa principal.

```text
/homes/remote /etc/auto.mock-homes --timeout=60
```

Abrí `vim /etc/auto.mock-homes` y guardá este mapa comodín.

```text
* -fstype=nfs,rw server.example.com:/exports/home/&
```

```bash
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
EDITOR=vim crontab -u bruce -e
```

Agregá esta línea, guardá y comprobá el resultado con `crontab -u bruce -l`.

```cron
45 0 * * * echo "EX200 Practice Test!"
```

### 8. Copia de fstab con ACL

```bash
dnf install -y acl
cp /etc/fstab /var/tmp/fstab
chown root:admins /var/tmp/fstab
chmod 664 /var/tmp/fstab
setfacl -b /var/tmp/fstab
setfacl -m u:harry:rw-,u:bruce:r--,u:natasha:---,g::rw-,m::rw-,o::r-- /var/tmp/fstab
getfacl /var/tmp/fstab
```

### 9. NTP con time.google.com

**Qué pide.** El reloj de Node1 tiene que tomar la hora por NTP de `time.google.com` y de ningún otro servidor. En RHEL eso lo hace chrony, con dos programas que conviene no confundir. [Documentación de chrony en RHEL 10](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/configuring_time_synchronization/using-chrony)

| Programa | Qué es | Cómo se usa |
|---|---|---|
| `chronyd` | El servicio que sincroniza en segundo plano y lee `/etc/chrony.conf` | Con `systemctl` |
| `chronyc` | El cliente para consultarle el estado | `chronyc sources`, `chronyc tracking` |

Si escribís `chronyd sources`, responde `Invalid directive sources at line 1`, porque toma `sources` como una línea de configuración. Para consultar, siempre es `chronyc`.

| Requisito del enunciado | Cómo se cumple |
|---|---|
| *only time source* | En `chrony.conf` queda una sola fuente activa: `server time.google.com` |
| *enabled and active* | `systemctl enable` y `restart` de `chronyd` |
| *persist across reboots* | El archivo editado y el servicio habilitado |
| *Verify that the system clock is synchronized* | `chronyc sources` muestra `^*` |

Hacé Q1 antes de esta pregunta. El nombre `time.google.com` se resuelve con el DNS 8.8.8.8 que configura Q1.

**1. Editá la configuración.** Abrí `vim /etc/chrony.conf`. Comentá con `#` la línea `pool` que trae el sistema y la línea `sourcedir /run/chrony-dhcp`, que puede sumar servidores NTP ofrecidos por DHCP. Comentá también cualquier otra línea activa `server`, `peer` o `refclock`. Después agregá esta fuente, donde `iburst` acelera la primera sincronización.

```text
#pool 2.almalinux.pool.ntp.org iburst
#sourcedir /run/chrony-dhcp
server time.google.com iburst
```

Verificá que solo quede esa fuente activa.

```bash
grep -E '^(pool|server|peer|refclock|sourcedir)' /etc/chrony.conf
```

**2. Habilitá y reiniciá el servicio.** Sin el `restart`, chronyd sigue usando la configuración anterior.

```bash
systemctl enable chronyd
systemctl restart chronyd
```

**3. Verificá la sincronización.**

```bash
chronyc sources
chronyc tracking
timedatectl
```

Así se ve una sincronización correcta.

```text
MS Name/IP address         Stratum Poll Reach LastRx Last sample
===============================================================================
^* time2.google.com              1   6   377    56   +731us[+1065us] +/-   23ms
```

- `^` indica un servidor NTP y `*` indica la fuente seleccionada.
- Si aparece `^?`, chrony todavía no contactó al servidor. Esperá unos segundos y repetí `chronyc sources`.
- Google contesta con varios servidores, así que el nombre puede ser `time1`, `time2` u otro de `google.com`.
- `chronyc tracking` debe mostrar `Leap status : Normal`.
- `timedatectl` debe mostrar `System clock synchronized: yes`.

### 10. Copia de archivos por tamaño

Usá `find -size` con `-exec cp`. Los límites en bytes incluyen todo el intervalo pedido sin el redondeo de `-size -5M`. `cp -a --parents` conserva los atributos y distingue archivos con el mismo nombre.

```bash
mkdir -p /find/largefiles
cd /etc
find . -type f -size +921600c -size -5242880c \
  -exec cp -a --parents {} /find/largefiles/ \;
cd -
```

### 11. Mensajes de arranque

```bash
grubby --update-kernel=ALL --remove-args='rhgb quiet'
grubby --info=ALL | grep '^args='
```

Después de reiniciar, comprobá con `cat /proc/cmdline` que no aparezcan `rhgb` ni `quiet`.

### 12. Archivo comprimido de /var/tmp

```bash
tar -czvf /root/backup.tar.gz -C / var/tmp
tar -tzvf /root/backup.tar.gz
```

### 13. Permisos predeterminados de bruce

Entrá como bruce y editá `.bashrc` y `.bash_profile`.

```bash
su - bruce
vim ~/.bashrc ~/.bash_profile
```

Agregá `umask 0277` al final de ambos archivos. En Vim podés usar `:next` para pasar al segundo archivo después de guardar el primero. Salí de la sesión de bruce con `exit`. Como root, comprobá la máscara de una nueva sesión.

```bash
su - bruce -c umask
```

La máscara `0277` deja los archivos en `0400` y los directorios en `0500`.

### 14. Política de contraseñas para cuentas nuevas

Hacé esta tarea después de asignar las contraseñas de Q4. Abrí `vim /etc/login.defs` y reemplazá la definición activa de `PASS_MAX_DAYS`.

```text
PASS_MAX_DAYS 30
```

Abrí `vim /etc/security/pwquality.conf` y ajustá estos valores. Si ya hay definiciones activas de esas opciones, reemplazalas.

```ini
minlen = 9
dcredit = 0
ucredit = 0
lcredit = 0
ocredit = 0
enforce_for_root
```

`useradd` aplica los 30 días a las cuentas nuevas. PAM comprueba la longitud al establecer la contraseña. En Q15 podés verificar el vencimiento con `chage -l jane`. [Documentación de PAM en RHEL 10](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/configuring_authentication_and_authorization_in_rhel/configuring-user-authentication-using-authselect)

### 15. Sudo para jane y admins

```bash
useradd -m jane
passwd jane
EDITOR=vim visudo -f /etc/sudoers.d/mock-exam
```

Elegí para jane una contraseña que cumpla Q14. En `visudo` guardá estas dos reglas.

```sudoers
jane ALL=(ALL:ALL) ALL
%admins ALL=(ALL:ALL) NOPASSWD: ALL
```

```bash
chmod 0440 /etc/sudoers.d/mock-exam
visudo -c
sudo -l -U jane
sudo -l -U harry
chage -l jane
```

### 16. Script de inicio de sesión de jane

```bash
su - jane
vim ~/search_bash.sh
```

Guardá este script en el home de jane.

```bash
#!/bin/bash
grep bash /etc/passwd > "$HOME/bash-users.txt"
```

```bash
chmod u+x ~/search_bash.sh
vim ~/.bash_profile
```

Agregá esta línea al final del perfil.

```bash
"$HOME/search_bash.sh"
```

Volvé a root con `exit` y comprobá que el contenido coincida al iniciar otra sesión.

```bash
su - jane -c true
grep bash /etc/passwd | diff -u - /home/jane/bash-users.txt
```

## Node2

### 17. Restablecer la contraseña de root

1. Reiniciá node2 y pulsá `e` sobre la entrada de arranque en GRUB.
2. Agregá `rd.break` al final de la línea que empieza con `linux`. Si usás la consola serie, poné `console=ttyS0,115200n8` después de `console=tty0` para ver el shell de emergencia en esa consola.
3. Arrancá con `Ctrl+X`. En el shell de emergencia, ejecutá lo siguiente y escribí `rootpass` cuando `passwd` lo pida. [Procedimiento de recuperación de Red Hat](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_basic_system_settings/managing-users-and-groups_configuring-basic-system-settings)

```bash
mount -o remount,rw /sysroot
chroot /sysroot
passwd
touch /.autorelabel
exit
exit
```

Esperá a que termine el reetiquetado de SELinux. Si node2 todavía necesita repositorios para instalar los paquetes de las siguientes tareas, configurá en node2 los mismos repositorios de Q2.

### 18. vgstore y lvdata de 50 extents

Confirmá que `/dev/vdc` sea el disco vacío de 5 GiB. Las tres particiones de Q18–Q20 comparten la misma tabla GPT.

```bash
lsblk -f /dev/vdc
parted /dev/vdc print
```

En el disco vacío, `parted print` puede indicar que todavía no hay tabla de particiones. Una vez verificado el disco, creá la tabla GPT y el volumen.

```bash
parted /dev/vdc mklabel gpt
parted /dev/vdc mkpart primary 1MiB 513MiB
parted /dev/vdc set 1 lvm on
udevadm settle
pvcreate /dev/vdc1
vgcreate -s 8M vgstore /dev/vdc1
lvcreate -n lvdata -l 50 vgstore
mkfs.ext4 /dev/vgstore/lvdata
mkdir -p /mnt/data
blkid /dev/vgstore/lvdata
vim /etc/fstab
```

Agregá esta entrada con el UUID que mostró `blkid` para `lvdata`.

```fstab
UUID=UUID_DE_LVDATA /mnt/data ext4 defaults 0 2
```

```bash
systemctl daemon-reload
mount /mnt/data
vgdisplay vgstore
lvdisplay /dev/vgstore/lvdata
df -h /mnt/data
```

### 19. Swap persistente de 512 MiB

```bash
parted /dev/vdc mkpart primary linux-swap 513MiB 1025MiB
udevadm settle
mkswap /dev/vdc2
blkid /dev/vdc2
vim /etc/fstab
```

Agregá esta entrada con el UUID de `/dev/vdc2`. Conservá la entrada de swap que ya existe.

```fstab
UUID=UUID_DE_VDC2 none swap defaults 0 0
```

```bash
systemctl daemon-reload
swapon -a
swapon --show
```

### 20. Ampliar lvdata a 85 extents

```bash
parted /dev/vdc mkpart primary 1025MiB 1537MiB
parted /dev/vdc set 3 lvm on
udevadm settle
pvcreate /dev/vdc3
vgextend vgstore /dev/vdc3
lvextend -l 85 /dev/vgstore/lvdata /dev/vdc3
resize2fs /dev/vgstore/lvdata
pvs
lvdisplay /dev/vgstore/lvdata
df -h /mnt/data
```

### 21. Perfil recomendado de tuned

```bash
dnf install -y tuned
systemctl enable --now tuned
tuned-adm recommend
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
mkdir -p /etc/systemd/journald.conf.d /var/log/journal
vim /etc/systemd/journald.conf.d/persistent.conf
```

Guardá esta configuración.

```ini
[Journal]
Storage=persistent
```

```bash
systemd-tmpfiles --create --prefix=/var/log/journal
systemctl restart systemd-journald
journalctl --flush
journalctl --list-boots
```

### 24. SSH de root en Node2 a natasha en Node1

```bash
dnf install -y openssh-clients
ssh-keygen -t ed25519
```

Aceptá la ruta predeterminada y dejá vacía la frase de paso para practicar la conexión sin interacción. Si ya existe `/root/.ssh/id_ed25519` y podés usarla sin interacción, reutilizala.

```bash
ssh-copy-id -i /root/.ssh/id_ed25519.pub natasha@rhel-node1.example.com
ssh -o BatchMode=yes natasha@rhel-node1.example.com true
scp /etc/fstab natasha@rhel-node1.example.com:/home/natasha/
ssh -o BatchMode=yes natasha@rhel-node1.example.com 'chmod 0600 ~/fstab && stat -c "%U %a" ~/fstab'
```

Confirmá la huella de Node1 en la primera conexión. `ssh-copy-id` pide la contraseña de natasha de Q4. La copia queda en `/home/natasha/fstab`.

### 25. Trabajo at y timer de systemd

Antes de las 21:30 en la hora local de node2, programá el trabajo único de russ.

```bash
dnf install -y at
systemctl enable --now atd
date
su - russ
at 21:30
```

En el prompt `at>`, ingresá el comando y presioná `Ctrl+D`. Verificá el trabajo con `atq` y volvé a root con `exit`.

```bash
echo 'EX200 Mock Practice 1 Complete!' >> /home/russ/practice.log
```

Creá el script, el servicio y el timer de calendario persistente. Si se perdió alguna ejecución mientras el timer estaba inactivo, systemd dispara el servicio al reactivarlo. [Manual de systemd.timer](https://www.freedesktop.org/software/systemd/man/259/systemd.timer.html)

En `vim /usr/local/bin/log.sh`, guardá este script.

```bash
#!/bin/bash
logger -p local0.notice -t rhcsa-practice 'RHCSA Practice Exam 1 Complete!'
```

```bash
chmod 0755 /usr/local/bin/log.sh
restorecon -v /usr/local/bin/log.sh
```

En `vim /etc/systemd/system/log.service`, guardá la unidad de servicio.

```ini
[Unit]
Description=Registra la finalización del examen de práctica

[Service]
Type=oneshot
ExecStart=/usr/local/bin/log.sh
```

En `vim /etc/systemd/system/log.timer`, guardá el timer de un minuto.

```ini
[Unit]
Description=Registra cada minuto la finalización del examen de práctica

[Timer]
OnCalendar=*-*-* *:*:00
Persistent=true
AccuracySec=1s
Unit=log.service

[Install]
WantedBy=timers.target
```

```bash
systemctl daemon-reload
systemctl enable --now log.timer
systemctl list-timers log.timer
journalctl -t rhcsa-practice -f
```

Cuando veas el mensaje en dos ejecuciones sucesivas, salí de `journalctl` con `Ctrl+C`. Abrí `vim /etc/systemd/system/log.timer`, reemplazá la directiva `OnCalendar` por `OnCalendar=hourly` y actualizá la descripción.

```bash
systemctl daemon-reload
systemctl restart log.timer
systemctl list-timers log.timer
```

## Corrección y cierre en el host

Volvé al host con `Ctrl+]` si estás en una consola serie. Durante el intento podés corregir sin reiniciar con `sudo REBOOT=0 lab grade examen3`. Q11 puede seguir pendiente hasta que el nodo arranque con los nuevos argumentos de kernel.

Para la corrección final, ejecutá el siguiente comando. El evaluador reinicia ambas VMs y muestra el puntaje y la ubicación del reporte.

```bash
sudo lab grade examen3
```

Cuando hayas terminado de revisar el reporte, cerrá el intento y apagá las VMs.

```bash
sudo lab finish
```
