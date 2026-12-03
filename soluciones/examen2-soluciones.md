# Examen 2 — Soluciones de referencia

## node1

### 1. Red IPv4 + IPv6
```bash
nmcli con add type ethernet con-name lab ifname enp1s0 \
  ipv4.method manual ipv4.addresses 172.25.250.11/24 \
  ipv4.gateway 172.25.250.1 ipv4.dns 172.25.250.1 \
  ipv6.method manual ipv6.addresses fd00:250::11/64
nmcli con up lab
hostnamectl set-hostname node1.lab.example.com
ip a
```

### 2. Repos — igual que en el examen 1.

### 3. httpd en 8088 con DocumentRoot /srv/web
```bash
vim /etc/httpd/conf/httpd.conf
#   Listen 8088
#   DocumentRoot "/srv/web"
#   <Directory "/srv/web">
#       AllowOverride None
#       Require all granted
#   </Directory>
semanage port -a -t http_port_t -p tcp 8088     # si ya existe: -m en vez de -a
semanage fcontext -a -t httpd_sys_content_t '/srv/web(/.*)?'
restorecon -Rv /srv/web
firewall-cmd --permanent --add-port=8088/tcp && firewall-cmd --reload
systemctl enable --now httpd
curl http://localhost:8088
```

### 4. Usuarios
```bash
groupadd -g 4000 devops
useradd -u 4001 -G devops ana
useradd -G devops luis
useradd -s /sbin/nologin guest1
for u in ana luis guest1; do echo 'flectrag' | passwd --stdin $u; done
```

### 5. /srv/devops
```bash
mkdir -p /srv/devops
chown root:devops /srv/devops
chmod 3770 /srv/devops         # 2000 SGID + 1000 sticky + 770
```

### 6. Cron
```bash
crontab -e -u ana
*/5 * * * 1-5 /usr/bin/date >> /tmp/ana-date.log
```

### 7. Timer
```bash
cat > /etc/systemd/system/cleanup.service <<'EOF'
[Unit]
Description=Limpieza de /tmp/*.tmp

[Service]
Type=oneshot
ExecStart=/bin/bash -c 'rm -f /tmp/*.tmp'
EOF
cat > /etc/systemd/system/cleanup.timer <<'EOF'
[Unit]
Description=Limpieza diaria

[Timer]
OnCalendar=*-*-* 02:30:00

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload && systemctl enable --now cleanup.timer
```
Ojo: `PrivateTmp=` no debe estar activo en el servicio, o borraría en un /tmp privado.

### 8. NTP — igual que en el examen 1.

### 9. Autofs comodín
```bash
dnf install -y autofs
echo '/rhome /etc/auto.rhome' >> /etc/auto.master
echo '* -rw classroom.lab.example.com:/rhome/&' > /etc/auto.rhome
systemctl enable --now autofs
su - remoteuser2 -c 'ls ~'
```

### 10. find
```bash
mkdir -p /root/tomfiles
find / -user tom -type f -exec cp -p {} /root/tomfiles/ \; 2>/dev/null
```

### 11. grep
```bash
grep -i seven /opt/rhcsa/palabras.txt > /root/seven.txt
```

### 12. tar
```bash
tar -czf /root/etc-backup.tar.gz /etc
```

### 13. Script
```bash
cat > /usr/local/bin/sysinfo <<'EOF'
#!/bin/bash
if [ $# -gt 0 ]; then
    echo "Uso: $0 (sin argumentos)" >&2
    exit 1
fi
echo "Hostname: $(hostname)"
echo "Kernel: $(uname -r)"
exit 0
EOF
chmod 755 /usr/local/bin/sysinfo
```

### 14. sudo limitado
```bash
echo '%devops ALL=(root) NOPASSWD: /usr/bin/systemctl' > /etc/sudoers.d/devops
visudo -c
```

### 15. Vencimiento
```bash
chage -M 60 luis && chage -l luis
```

### 16. Enlaces
```bash
ln -s /etc/hosts /root/hosts-link
ln /etc/fstab /root/fstab-hard
ls -li /etc/fstab /root/fstab-hard
```

### 17. Flatpak — igual que en el examen 1.

## node2

### 18. Reset de root — igual que en el examen 1 (contraseña flectrag).

### 19. Repos — igual que en el examen 1.

### 20. vo a 300-330 MiB
```bash
vgs myvg                      # ver espacio libre
lvextend -r -L 320M /dev/myvg/vo
```
Si faltara espacio: `pvcreate /dev/vdcN && vgextend myvg /dev/vdcN`.

### 21. Swap 750 MiB
```bash
parted /dev/vdc mklabel gpt
parted /dev/vdc mkpart swap1 linux-swap 1MiB 751MiB
udevadm settle; mkswap /dev/vdc1
echo "UUID=$(blkid -s UUID -o value /dev/vdc1) none swap defaults 0 0" >> /etc/fstab
swapon -a; swapon --show
```

### 22. appvg / applv
```bash
parted /dev/vdc mkpart lvm1 751MiB 1775MiB
parted /dev/vdc set 2 lvm on; udevadm settle
pvcreate /dev/vdc2
vgcreate -s 8M appvg /dev/vdc2
lvcreate -n applv -l 60 appvg
mkfs.xfs /dev/appvg/applv
mkdir /app
echo '/dev/appvg/applv /app xfs defaults 0 0' >> /etc/fstab
systemctl daemon-reload; mount -a
```

### 23. tuned
```bash
tuned-adm profile throughput-performance && tuned-adm active
```

### 24. Parámetro de kernel
```bash
grubby --update-kernel=ALL --args="audit_backlog_limit=8192"
grubby --info=ALL | grep args
```

## Bono B1 — Podman rootless con Quadlet
```bash
# como root
useradd podmgr && echo 'flectrag' | passwd --stdin podmgr
dnf install -y container-tools
loginctl enable-linger podmgr
# conectarse COMO podmgr por SSH (no con su), para tener sesión systemd de usuario:
ssh podmgr@node1
mkdir -p ~/html ~/.config/containers/systemd
echo PODMAN-OK > ~/html/index.html
cat > ~/.config/containers/systemd/webapp.container <<'EOF'
[Container]
ContainerName=webapp
Image=registry.access.redhat.com/ubi9/httpd-24
PublishPort=8080:8080
Volume=/home/podmgr/html:/var/www/html:Z

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user start webapp.service
curl http://localhost:8080
```
