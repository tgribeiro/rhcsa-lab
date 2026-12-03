# Examen 4 — Soluciones de referencia

> Hay más de una forma correcta. Ejecutá los comandos como root en el nodo indicado, salvo donde se especifique otro usuario.

## node1

### 1. Red estática y dominio de búsqueda
```bash
nmcli device status                     # confirmá el nombre de la interfaz
nmcli con add type ethernet con-name lab ifname enp1s0 \
  ipv4.method manual ipv4.addresses 172.25.250.11/24 \
  ipv4.gateway 172.25.250.1 ipv4.dns 172.25.250.1 \
  ipv4.dns-search lab.example.com connection.autoconnect yes
nmcli con up lab
hostnamectl set-hostname node1.lab.example.com
cat /etc/resolv.conf
getent hosts classroom.lab.example.com
```

### 2. Repositorios
```bash
cat > /etc/yum.repos.d/lab.repo <<'REPO'
[BaseOS]
name=BaseOS
baseurl=http://classroom.lab.example.com/repo/BaseOS
enabled=1
gpgcheck=1
gpgkey=http://classroom.lab.example.com/RPM-GPG-KEY-lab

[AppStream]
name=AppStream
baseurl=http://classroom.lab.example.com/repo/AppStream
enabled=1
gpgcheck=1
gpgkey=http://classroom.lab.example.com/RPM-GPG-KEY-lab
REPO
dnf repolist && dnf makecache
```

### 3. httpd en el puerto 85
```bash
sed -i -E 's/^Listen[[:space:]]+(80|82)$/Listen 85/' /etc/httpd/conf/httpd.conf
printf '%s\n' RHCSA-WEB-85-OK > /var/www/html/index.html
restorecon -v /var/www/html/index.html
semanage port -a -t http_port_t -p tcp 85
httpd -t
systemctl enable --now firewalld
firewall-cmd --permanent --add-port=85/tcp
firewall-cmd --reload
systemctl enable --now httpd
getenforce
```

Si el puerto ya tiene otro tipo SELinux, usá `semanage port -m -t http_port_t -p tcp 85`. Desde classroom, verificá con `curl -fsS http://node1.lab.example.com:85/`.

### 4. Usuarios y grupo
```bash
groupadd -g 5000 finance
useradd -m -u 5001 -g finance russ
useradd -m -G finance kate
useradd -s /sbin/nologin bob
printf '%s\n' 'russ:atenea' 'kate:atenea' 'bob:atenea' | chpasswd
id russ
id kate
getent passwd bob
```

### 5. Directorio colaborativo
```bash
install -d -o root -g finance -m 3770 /srv/finance
stat -c '%G %a' /srv/finance
```

### 6. Autofs indirecto
```bash
dnf install -y autofs nfs-utils
cat > /etc/auto.master.d/homes.autofs <<'AUTOFS'
/homes /etc/auto.homes --timeout=60
AUTOFS
cat > /etc/auto.homes <<'AUTOFS'
remote -rw classroom:/exports/share
AUTOFS
systemctl enable --now autofs
ls -l /homes/remote/info.txt
findmnt /homes/remote
```

### 7. Cron de kate
```bash
dnf install -y cronie
systemctl enable --now crond
crontab -u kate -e
```

Agregá esta línea al crontab:

```cron
30 12 * * * logger "EX200 mock3"
```

### 8. ACL de la copia de fstab
```bash
dnf install -y acl
install -o root -g root -m 0644 /etc/fstab /var/tmp/fstab
setfacl -m u:russ:rw,u:kate:---,o::r-- /var/tmp/fstab
getfacl /var/tmp/fstab
```

### 9. NTP
En `/etc/chrony.conf`, comentá las líneas `pool` de fábrica y agregá:

```text
server classroom.lab.example.com iburst
```

```bash
systemctl enable chronyd
systemctl restart chronyd
chronyc -n sources -v
```

### 10. Búsqueda por tamaño y copia con atributos
Hacé la copia una vez instalados todos los paquetes de las tareas de node1. Las rutas relativas evitan que dos archivos con el mismo nombre se sobrescriban.

```bash
mkdir -p /root/sizefiles
cd /usr/share/doc
find . -type f -size +30k -size -50k \
  -exec cp -a --parents -t /root/sizefiles/ -- {} +
```

### 11. Argumentos del kernel
```bash
grubby --update-kernel=ALL --remove-args=crashkernel
grubby --info=ALL | grep '^args='
```

Después de reiniciar, verificá los argumentos activos con `cat /proc/cmdline`.

### 12. Archivo comprimido de /var/log
```bash
tar -C / -czf /root/log-backup.tar.gz var/log
tar -tzf /root/log-backup.tar.gz | head
```

### 13. Parámetros de login.defs
Editá `/etc/login.defs` y dejá una sola definición activa para cada parámetro:

```text
PASS_MAX_DAYS 60
PASS_MIN_LEN 9
```

### 14. Sudo de russ y finance
Abrí `visudo -f /etc/sudoers.d/finance` y guardá:

```sudoers
russ ALL=(ALL:ALL) PASSWD: ALL
%finance ALL=(root) NOPASSWD: /usr/bin/systemctl
```

```bash
chmod 0440 /etc/sudoers.d/finance
visudo -c
sudo -l -U russ
sudo -l -U kate
```

### 15. Saludo de kate
```bash
runuser -u kate -- sh -c 'printf "%s\n" "echo Bienvenida al EX200" >> "$1"' \
  sh /home/kate/.bash_profile
su - kate -c true
su - russ -c true
```

### 16. SSH y scp de russ a node2
Después de la tarea 20, en node2:

```bash
useradd -m russ
printf '%s\n' 'russ:atenea' | chpasswd
```

En node1, ejecutá `dnf install -y openssh-clients` y después `su - russ`. Como russ:

```bash
ssh-keygen -t ed25519 -N '' -f ~/.ssh/id_ed25519
ssh-copy-id -i ~/.ssh/id_ed25519.pub russ@node2
ssh -o BatchMode=yes node2 true
scp /etc/hosts node2:/home/russ/hosts-node1
ssh -o BatchMode=yes node2 'test -f /home/russ/hosts-node1'
exit
```

`ssh-copy-id` pide la contraseña inicial de russ en node2.

### 17. Trabajo at de kate
```bash
dnf install -y at
systemctl enable --now atd
runuser -l kate -c 'echo /usr/bin/date | at 09:00 tomorrow'
runuser -l kate -c atq
```

Como kate, podés inspeccionar el trabajo pendiente con `at -c <ID>`.

### 18. Booleano de SELinux
```bash
setsebool -P httpd_enable_homedirs on
getsebool httpd_enable_homedirs
```

### 19. Remoto Flatpak de kate
```bash
dnf install -y flatpak
runuser -l kate -c 'flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo'
runuser -l kate -c 'flatpak remotes --user'
```

## node2

### 20. Reset de contraseña de root
1. Reiniciá node2 y pulsá `e` en la entrada del kernel en GRUB.
2. Agregá `rd.break` al final de la línea que empieza con `linux`. Si usás la consola serie, poné `console=ttyS0,115200n8` después de `console=tty0` para que el shell de emergencia salga por la consola serie.
3. Arrancá con `Ctrl+X`.

```bash
mount -o remount,rw /sysroot
chroot /sysroot
passwd root                  # escribí atenea
touch /.autorelabel
exit
exit
```

Esperá a que termine el reetiquetado de SELinux.

### 21. Repositorios — repetí la tarea 2 en node2.

### 22. Ampliar myvg y dejar vo en 85 extents
Verificá primero que `/dev/vdc` esté vacío, como en el snapshot base. Las tareas 22, 23 y 24 comparten ese disco y usan la misma tabla GPT.

```bash
lsblk -f /dev/vdc
vgs -o vg_name,vg_extent_size,vg_free myvg
parted -s /dev/vdc mklabel gpt
parted -s /dev/vdc mkpart myvg-pv 1MiB 513MiB
parted -s /dev/vdc set 1 lvm on
udevadm settle
pvcreate /dev/vdc1
vgextend myvg /dev/vdc1
lvextend -r -l 85 /dev/myvg/vo
pvs -o pv_name,vg_name /dev/vdc1
lvs /dev/myvg/vo
df -h /reports
```

### 23. datavg con PE de 16 MiB y datalv de 20 extents
```bash
parted -s /dev/vdc mkpart datavg-pv 513MiB 1025MiB
parted -s /dev/vdc set 2 lvm on
udevadm settle
pvcreate /dev/vdc2
vgcreate -s 16M datavg /dev/vdc2
lvcreate -n datalv -l 20 datavg
mkfs.ext4 /dev/datavg/datalv
mkdir -p /mnt/data
printf 'UUID=%s /mnt/data ext4 defaults 0 2\n' \
  "$(blkid -s UUID -o value /dev/datavg/datalv)" >> /etc/fstab
systemctl daemon-reload
mount /mnt/data
findmnt /mnt/data
```

### 24. Swap adicional de 512 MiB
```bash
parted -s /dev/vdc mkpart lab-swap linux-swap 1025MiB 1537MiB
udevadm settle
mkswap /dev/vdc3
printf 'UUID=%s none swap defaults 0 0\n' \
  "$(blkid -s UUID -o value /dev/vdc3)" >> /etc/fstab
systemctl daemon-reload
swapon -a
swapon --show
```

### 25. Perfil de tuned recomendado
```bash
systemctl enable --now tuned
tuned-adm profile "$(tuned-adm recommend)"
tuned-adm active
```

### 26. Journal persistente
```bash
mkdir -p /etc/systemd/journald.conf.d /var/log/journal
cat > /etc/systemd/journald.conf.d/persistent.conf <<'JOURNALD'
[Journal]
Storage=persistent
JOURNALD
systemd-tmpfiles --create --prefix=/var/log/journal
systemctl restart systemd-journald
journalctl --flush
journalctl --list-boots
```

### 27. Backup diario con timer persistente
```bash
cat > /etc/systemd/system/backup.service <<'UNIT'
[Unit]
Description=Copia de seguridad de /etc

[Service]
Type=oneshot
ExecStart=/usr/bin/tar -C / -czf /root/etc-backup.tar.gz etc
UNIT
cat > /etc/systemd/system/backup.timer <<'UNIT'
[Unit]
Description=Copia diaria de /etc

[Timer]
OnCalendar=*-*-* 01:00:00
Persistent=true
Unit=backup.service

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now backup.timer
systemctl start backup.service
systemctl list-timers backup.timer
tar -tzf /root/etc-backup.tar.gz | head
```
