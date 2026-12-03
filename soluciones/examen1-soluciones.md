# Examen 1 — Soluciones de referencia

> Hay más de una forma correcta. Estas son las más directas para el examen.

## node1

### 1. Red (desde la consola de node1)
```bash
nmcli device status                      # ver nombre de la interfaz (p. ej. enp1s0)
nmcli con add type ethernet con-name lab ifname enp1s0 \
  ipv4.method manual ipv4.addresses 172.25.250.11/24 \
  ipv4.gateway 172.25.250.1 ipv4.dns 172.25.250.1 autoconnect yes
nmcli con up lab
hostnamectl set-hostname node1.lab.example.com
ping -c2 classroom.lab.example.com
```
Desde acá conviene seguir por SSH: `ssh root@node1` (contraseña redhat).

### 2. Repositorios
```bash
cat > /etc/yum.repos.d/lab.repo <<'EOF'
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
EOF
dnf repolist && dnf makecache
```
Alternativa: `dnf config-manager --add-repo <url>` y luego agregar `gpgkey=` en el archivo generado.

### 3. Web en el puerto 82
```bash
systemctl start httpd; systemctl status httpd     # falla: puerto 82 no permitido
semanage port -a -t http_port_t -p tcp 82
ls -Z /var/www/html/index.html                    # user_tmp_t -> incorrecto
restorecon -Rv /var/www/html
firewall-cmd --permanent --add-port=82/tcp && firewall-cmd --reload
systemctl enable --now httpd
curl http://localhost:82
```
Pista: `sealert -a /var/log/audit/audit.log` o `ausearch -m avc -ts recent`.

### 4. Usuarios y grupo
```bash
groupadd sysadms
useradd -G sysadms natasha
useradd -G sysadms harry
useradd -s /sbin/nologin sarah
for u in natasha harry sarah; do echo 'trootent' | passwd --stdin $u; done
# o: echo 'natasha:trootent' | chpasswd
```

### 5. /common/admin
```bash
mkdir -p /common/admin
chgrp sysadms /common/admin
chmod 2770 /common/admin
```

### 6. Cron
```bash
crontab -e -u natasha
23 14 * * * /usr/bin/logger "EX200 in progress"
```

### 7. Timer systemd
```bash
cat > /etc/systemd/system/disk-report.service <<'EOF'
[Unit]
Description=Reporte de disco

[Service]
Type=oneshot
ExecStart=/bin/bash -c '/usr/bin/df -h > /root/disk-report.txt'
EOF
cat > /etc/systemd/system/disk-report.timer <<'EOF'
[Unit]
Description=Reporte de disco diario

[Timer]
OnCalendar=*-*-* 03:00:00
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now disk-report.timer
systemctl list-timers disk-report.timer
```

### 8. NTP
```bash
vim /etc/chrony.conf       # comentar "pool ..." y agregar:
server classroom.lab.example.com iburst
systemctl enable --now chronyd; systemctl restart chronyd
chronyc sources -v
```

### 9. Autofs
```bash
dnf install -y autofs
echo '/rhome /etc/auto.rhome' >> /etc/auto.master
echo 'remoteuser1 -rw classroom.lab.example.com:/rhome/remoteuser1' > /etc/auto.rhome
systemctl enable --now autofs
su - remoteuser1 -c pwd
```

### 10. alex
```bash
useradd -u 3456 alex && echo 'trootent' | passwd --stdin alex
```

### 11. find
```bash
mkdir -p /root/findfiles
find / -user jacques -type f -exec cp -p {} /root/findfiles/ \; 2>/dev/null
```

### 12. grep
```bash
grep ich /opt/rhcsa/palabras.txt > /root/lines.txt
```

### 13. tar
```bash
tar -cjvf /root/backup.tar.bz2 /usr/local
```

### 14. Script
```bash
cat > /usr/local/bin/mysearch <<'EOF'
#!/bin/bash
find /usr -type f -size -10k -perm -2000 > /root/myfiles.txt
EOF
chmod +x /usr/local/bin/mysearch && mysearch && cat /root/myfiles.txt
```

### 15. sudo
```bash
echo '%sysadms ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/sysadms
visudo -c
```

### 16. umask de natasha
```bash
echo 'umask 077' >> /home/natasha/.bashrc
su - natasha -c umask        # 0077
```

### 17. Vencimiento de contraseñas
```bash
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS   20/' /etc/login.defs
```

### 18. Flatpak
```bash
dnf install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remotes
```

## node2

### 19. Reset de contraseña de root (consola)
1. Reiniciá node2 y, en GRUB, pulsá `e` sobre la entrada del kernel.
2. Al final de la línea que empieza con `linux` agregá `rd.break` (si usás la consola serie `sudo lab console node2`, mové `console=ttyS0,115200n8` al final de la línea, para que el shell de emergencia salga por ahí).
3. `Ctrl+X` para arrancar.
```bash
mount -o remount,rw /sysroot
chroot /sysroot
passwd root                 # trootent
touch /.autorelabel
exit
exit                        # reinicia y re-etiqueta SELinux (tarda un poco)
```
Alternativa: `init=/bin/bash` → `mount -o remount,rw /` → `passwd` → `touch /.autorelabel` → `exec /sbin/init`.

### 20. Repos — igual que la tarea 2.

### 21. Redimensionar vo
```bash
lvs; df -h /reports
lvextend -r -L 250M /dev/myvg/vo       # -r agranda también el sistema de archivos (ext4)
df -h /reports
```

### 22. Swap 512 MiB
```bash
parted /dev/vdc mklabel gpt
parted /dev/vdc mkpart swap1 linux-swap 1MiB 513MiB
udevadm settle
mkswap /dev/vdc1
echo "UUID=$(blkid -s UUID -o value /dev/vdc1) none swap defaults 0 0" >> /etc/fstab
swapon -a; swapon --show
```

### 23. datavg / datalv
```bash
parted /dev/vdc mkpart lvm1 513MiB 1537MiB
parted /dev/vdc set 2 lvm on; udevadm settle
pvcreate /dev/vdc2
vgcreate -s 16M datavg /dev/vdc2
lvcreate -n datalv -l 40 datavg
mkfs.ext4 /dev/datavg/datalv
mkdir -p /mnt/data
echo '/dev/datavg/datalv /mnt/data ext4 defaults 0 0' >> /etc/fstab
systemctl daemon-reload; mount -a; df -h /mnt/data
```

### 24. tuned
```bash
tuned-adm recommend
tuned-adm profile $(tuned-adm recommend)
tuned-adm active
```

### 25. Journal persistente
```bash
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\n' > /etc/systemd/journald.conf.d/persistent.conf
systemctl restart systemd-journald
ls /var/log/journal/
```

**Antes de corregir:** `sudo lab grade` reinicia los dos nodos. Si querés probarlo vos primero: `systemctl reboot` en cada nodo y verificá que todo siga funcionando.
