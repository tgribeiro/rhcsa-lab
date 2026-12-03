# Kickstart node2 — laboratorio RHCSA
# node2 tiene red, pero la contraseña de root es aleatoria: hay que resetearla.
text
# Paquetes por HTTP desde classroom (la detección automática del CD-ROM se colgó
# en Anaconda de AlmaLinux 10.3). node2 tiene red durante la instalación.
# Raíz del DVD: dracut toma de acá images/install.img y Anaconda lee .treeinfo
# (que ya declara BaseOS y AppStream).
url --url=http://${CLASSROOM_IP}/repo
lang en_US.UTF-8
keyboard --vckeymap=${KEYMAP} --xlayouts='${KEYMAP}'
timezone ${TIMEZONE} --utc
rootpw --iscrypted ${ROOT_HASH}
selinux --enforcing
firewall --enabled --service=ssh
firstboot --disable
skipx
network --device=link --bootproto=static --ip=${NODE2_IP} --netmask=255.255.255.0 --gateway=${CLASSROOM_IP} --nameserver=${CLASSROOM_IP} --hostname=rhel-node2.${UDEMY_DOMAIN} --onboot=yes --activate
bootloader --location=mbr --boot-drive=vda --append="console=ttyS0,115200n8 console=tty0"
zerombr
ignoredisk --only-use=vda,vdb
clearpart --all --initlabel --drives=vda,vdb
reqpart
part /boot --fstype=xfs --size=1024 --ondisk=vda
part pv.00 --size=1 --grow --ondisk=vda
part pv.01 --size=1 --grow --ondisk=vdb
volgroup rhel pv.00
volgroup myvg pv.01
logvol / --vgname=rhel --name=root --fstype=xfs --size=12288
logvol swap --vgname=rhel --name=swap --size=1024
# ext4: XFS en AlmaLinux 10 exige mínimo 300 MiB y Anaconda agrandaría el LV
logvol /reports --vgname=myvg --name=vo --fstype=ext4 --size=180
services --enabled=sshd,chronyd,tuned
poweroff

%packages
@^minimal-environment
bash-completion
vim-enhanced
man-pages
man-db
tar
bzip2
policycoreutils-python-utils
chrony
tuned
lvm2
nfs-utils
%end

%post --log=/root/ks-post.log
set -x
mkdir -p /root/.ssh && chmod 700 /root/.ssh
echo "${GRADER_PUBKEY}" >> /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys

mkdir -p /etc/ssh/sshd_config.d
echo "PermitRootLogin yes" > /etc/ssh/sshd_config.d/01-rhcsa-lab.conf

mkdir -p /root/repos-originales
mv /etc/yum.repos.d/*.repo /root/repos-originales/ 2>/dev/null || true

sed -i '/^GRUB_TERMINAL/d;/^GRUB_SERIAL_COMMAND/d' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=10/' /etc/default/grub
cat >> /etc/default/grub <<'EOF'
GRUB_TERMINAL_INPUT="serial console"
GRUB_TERMINAL_OUTPUT="serial console"
GRUB_SERIAL_COMMAND="serial --speed=115200"
EOF
grub2-mkconfig -o /boot/grub2/grub.cfg

# Datos que deben sobrevivir al redimensionado del LV
echo "datos importantes - no borrar" > /reports/data.txt
dd if=/dev/urandom of=/reports/blob.bin bs=1M count=20 status=none
sha256sum /reports/blob.bin | awk '{print $1}' > /root/.rhcsa-blob.sha256

useradd -u 2001 -M -d /rhome/remoteuser1 remoteuser1
useradd -u 2002 -M -d /rhome/remoteuser2 remoteuser2
echo 'remoteuser1:redhat' | chpasswd
echo 'remoteuser2:redhat' | chpasswd

# --- Mock Exam 1 (Udemy): usuario russ / russpass (preguntas 22 y 25) ---
useradd russ
echo 'russ:russpass' | chpasswd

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

mkdir -p /usr/local/sbin
cat > /usr/local/sbin/rhcsa-firstboot.sh <<'EOF'
#!/bin/bash
# Perfil tuned incorrecto y journal no persistente (a corregir en el examen)
tuned-adm profile powersave
rm -rf /var/log/journal
sed -i 's/^#\?Storage=.*/#Storage=auto/' /etc/systemd/journald.conf
touch /var/lib/rhcsa-firstboot.done
systemctl disable rhcsa-firstboot.service
systemctl poweroff
EOF
chmod 755 /usr/local/sbin/rhcsa-firstboot.sh
cat > /etc/systemd/system/rhcsa-firstboot.service <<'EOF'
[Unit]
Description=Preparacion de escenarios del laboratorio RHCSA
After=multi-user.target tuned.service
ConditionPathExists=!/var/lib/rhcsa-firstboot.done

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/rhcsa-firstboot.sh

[Install]
WantedBy=multi-user.target
EOF
systemctl enable rhcsa-firstboot.service
%end
