# Kickstart node1 — laboratorio RHCSA
# node1 arranca con IP por DHCP: dejarla estática desde la consola es la tarea 1.
text
cdrom
lang en_US.UTF-8
keyboard --vckeymap=${KEYMAP} --xlayouts='${KEYMAP}'
timezone ${TIMEZONE} --utc
rootpw --iscrypted ${ROOT_HASH}
selinux --enforcing
firewall --enabled --service=ssh
firstboot --disable
skipx
network --device=link --bootproto=dhcp --onboot=yes --hostname=localhost.localdomain
bootloader --location=mbr --boot-drive=vda --append="console=ttyS0,115200n8 console=tty0 rhgb quiet"
zerombr
ignoredisk --only-use=vda
clearpart --all --initlabel --drives=vda
reqpart
part /boot --fstype=xfs --size=1024 --ondisk=vda
part pv.00 --size=1 --grow --ondisk=vda
volgroup rhel pv.00
logvol / --vgname=rhel --name=root --fstype=xfs --size=12288
logvol swap --vgname=rhel --name=swap --size=1024
services --enabled=sshd,chronyd
poweroff

%packages
@^minimal-environment
bash-completion
vim-enhanced
man-pages
man-db
tar
bzip2
gzip
policycoreutils-python-utils
setroubleshoot-server
chrony
tuned
lvm2
httpd
nfs-utils
%end

%post --log=/root/ks-post.log
set -x
# --- Acceso del evaluador (lab grade) ---
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo "${GRADER_PUBKEY}" >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys

# --- Root por SSH con contraseña (como en el entorno del examen) ---
mkdir -p /etc/ssh/sshd_config.d
echo "PermitRootLogin yes" > /etc/ssh/sshd_config.d/01-rhcsa-lab.conf

# --- Sin repositorios: configurarlos es parte del examen ---
mkdir -p /root/repos-originales
mv /etc/yum.repos.d/*.repo /root/repos-originales/ 2>/dev/null || true


# --- Nombres del laboratorio (el examen de Udemy pone DNS 8.8.8.8, que no los conoce) ---
cat >> /etc/hosts <<'EOF'
${CLASSROOM_IP} server.${UDEMY_DOMAIN} repo.${UDEMY_DOMAIN} classroom.${DOMAIN} classroom
${NODE1_UDEMY_IP} rhel-node1.${UDEMY_DOMAIN} rhel-node1
${NODE2_IP} rhel-node2.${UDEMY_DOMAIN} rhel-node2
EOF

# --- CA del laboratorio: https://repo.${UDEMY_DOMAIN} es de confianza ---
cat > /etc/pki/ca-trust/source/anchors/rhcsa-lab-ca.crt <<'EOF'
${LAB_CA_PEM}
EOF
update-ca-trust

# --- GRUB también por consola serie (virsh console) ---
sed -i '/^GRUB_TERMINAL/d;/^GRUB_SERIAL_COMMAND/d' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=10/' /etc/default/grub
cat >> /etc/default/grub <<'EOF'
GRUB_TERMINAL_INPUT="serial console"
GRUB_TERMINAL_OUTPUT="serial console"
GRUB_SERIAL_COMMAND="serial --speed=115200"
EOF
grub2-mkconfig -o /boot/grub2/grub.cfg

# --- Usuarios "LDAP" simulados para autofs (home en NFS de classroom) ---
useradd -u 2001 -M -d /rhome/remoteuser1 remoteuser1
useradd -u 2002 -M -d /rhome/remoteuser2 remoteuser2
echo 'remoteuser1:redhat' | chpasswd
echo 'remoteuser2:redhat' | chpasswd

# --- Escenario "find": archivos de jacques y tom repartidos ---
useradd -u 1601 jacques
useradd -u 1602 tom
for f in /var/lib/misc/.jq_cache /usr/share/doc/jq-notes.txt /opt/proyecto/plan.txt /etc/jq.conf.bak /srv/jq-data.csv; do
  mkdir -p "$(dirname "$f")"; echo "archivo de jacques: $f" > "$f"; chown jacques:jacques "$f"
done
for f in /var/log/tom-app.log /usr/local/share/tom.ini /opt/tom/readme.md /var/lib/tom/.tom-session; do
  mkdir -p "$(dirname "$f")"; echo "archivo de tom: $f" > "$f"; chown tom:tom "$f"
done

# --- Escenario "script": archivos SGID pequeños y grandes en /usr ---
mkdir -p /usr/local/share/rhcsa-sgid
for i in 1 2 3; do echo "sgid $i" > /usr/local/share/rhcsa-sgid/small$i; chmod 2755 /usr/local/share/rhcsa-sgid/small$i; done
dd if=/dev/zero of=/usr/local/share/rhcsa-sgid/big bs=1K count=20 status=none; chmod 2755 /usr/local/share/rhcsa-sgid/big
echo "sin sgid" > /usr/local/share/rhcsa-sgid/normal; chmod 0755 /usr/local/share/rhcsa-sgid/normal

# --- Escenario "grep": archivo de texto conocido ---
mkdir -p /opt/rhcsa
cat > /opt/rhcsa/palabras.txt <<'EOF'
The quick brown fox jumps over the lazy dog
Richard is a rich man who lives in Munich
seven samurai and seventy seven ships
The kitchen is clean
nothing special here
Seventeen sevens are not seventy
Zurich is a city; Ich bin ein Berliner
just another line
the system administrator rebooted node1
EOF

# --- Escenario web (se completa en el primer arranque) ---
mkdir -p /usr/local/sbin
cat > /usr/local/sbin/rhcsa-firstboot.sh <<'EOF'
#!/bin/bash
# Prepara escenarios que necesitan SELinux activo y luego apaga la VM
mkdir -p /srv/web
echo "RHCSA-WEB-82-OK" > /var/www/html/index.html
echo "RHCSA-WEB-8088-OK" > /srv/web/index.html
sed -i 's/^Listen 80$/Listen 82/' /etc/httpd/conf/httpd.conf
chcon -t user_tmp_t /var/www/html/index.html
systemctl disable --now httpd
touch /var/lib/rhcsa-firstboot.done
systemctl disable rhcsa-firstboot.service
systemctl poweroff
EOF
chmod 755 /usr/local/sbin/rhcsa-firstboot.sh
cat > /etc/systemd/system/rhcsa-firstboot.service <<'EOF'
[Unit]
Description=Preparacion de escenarios del laboratorio RHCSA
After=multi-user.target
ConditionPathExists=!/var/lib/rhcsa-firstboot.done

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/rhcsa-firstboot.sh

[Install]
WantedBy=multi-user.target
EOF
systemctl enable rhcsa-firstboot.service
%end
