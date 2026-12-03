#!/usr/bin/env bash
# =====================================================================
#  Instalador del laboratorio RHCSA EX200 sobre Ubuntu Server + KVM
#  Uso:  sudo ./install.sh            (instalación completa)
#        sudo ./install.sh --host     (solo servicios del host, sin VMs)
#        sudo ./install.sh --vms      (solo (re)crear las VMs)
# =====================================================================
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config.env
source "${SRC_DIR}/config.env"

WWW_DIR="/srv/rhcsa/www"
REPO_MNT="${WWW_DIR}/repo"
KEY_DIR="${DATA_DIR}/keys"
SECRETS_DIR="${DATA_DIR}/secrets"
GRADER_KEY="${KEY_DIR}/grader_ed25519"
CA_DIR="${KEY_DIR}/ca"

c_ok=$'\e[32m'; c_warn=$'\e[33m'; c_err=$'\e[31m'; c_end=$'\e[0m'
log()  { echo "${c_ok}[+]${c_end} $*"; }
warn() { echo "${c_warn}[!]${c_end} $*"; }
die()  { echo "${c_err}[x]${c_end} $*" >&2; exit 1; }

# ---------------------------------------------------------------------
preflight() {
  [[ $EUID -eq 0 ]] || die "Ejecutá con sudo."
  grep -qi ubuntu /etc/os-release || warn "No parece Ubuntu; sigo igual."
  grep -Eqw 'vmx|svm' /proc/cpuinfo || die "La CPU no expone VT-x/AMD-V. Activá la virtualización (VT-x/AMD-V) en el BIOS."
  local mem_gb; mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
  (( mem_gb >= 7 )) || warn "Solo ${mem_gb} GB de RAM: bajá VM_RAM_MB en config.env si el host se queda corto."
  local free_gb; free_gb=$(df -BG --output=avail /var/lib | tail -1 | tr -dc '0-9')
  (( free_gb >= 35 )) || warn "Solo ${free_gb} GB libres en /var/lib (recomendado: 35 GB: ISO ~10 GB + discos de VMs)."
  if grep -qw avx2 /proc/cpuinfo; then
    ISO_URLS="${ISO_URLS_V3}"
  else
    ISO_URLS="${ISO_URLS_V2}"
    warn "CPU sin AVX2 (x86-64-v2): se usará AlmaLinux 10 x86_64_v2. RHEL 10 oficial NO arrancaría en esta CPU."
  fi
}

# ---------------------------------------------------------------------
install_packages() {
  log "Instalando KVM/libvirt, Cockpit, nginx, NFS y chrony..."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -y -q qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients \
    virtinst libosinfo-bin cockpit cockpit-machines nginx nfs-kernel-server chrony \
    gettext-base openssl wget curl perl rsync
  # Ubuntu 26.04 (libvirt 12) puede traer libvirtd monolítico o los demonios modulares.
  if systemctl list-unit-files libvirtd.service --no-legend 2>/dev/null | grep -q libvirtd; then
    systemctl enable --now libvirtd
  else
    local s
    for s in virtqemud virtnetworkd virtstoraged virtnodedevd virtsecretd virtinterfaced virtnwfilterd virtproxyd; do
      systemctl enable --now "${s}.socket" 2>/dev/null || true
    done
  fi
  local u="${SUDO_USER:-}"
  if [[ -n "$u" && "$u" != root ]]; then
    usermod -aG libvirt,kvm "$u" && log "Usuario $u agregado a libvirt y kvm."
  fi
}

# ---------------------------------------------------------------------
prepare_dirs_and_keys() {
  install -d -m 755 "${DATA_DIR}" "${DATA_DIR}/iso" "${DATA_DIR}/reports" "${WWW_DIR}" "${LAB_HOME}"
  # Si la ISO ya está montada ahí (reinstalación), el punto de montaje es de solo lectura
  mountpoint -q "${REPO_MNT}" || install -d -m 755 "${REPO_MNT}"
  install -d -m 700 "${KEY_DIR}" "${SECRETS_DIR}"
  if [[ ! -f "${GRADER_KEY}" ]]; then
    ssh-keygen -q -t ed25519 -N '' -C "rhcsa-lab-grader" -f "${GRADER_KEY}"
    log "Llave del evaluador creada en ${GRADER_KEY}"
  fi
  # CA propia del laboratorio y certificado HTTPS de repo.example.com
  # (los nodos confían en la CA desde el kickstart).
  install -d -m 755 "${CA_DIR}"
  if [[ ! -f "${CA_DIR}/ca.crt" ]]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=RHCSA Lab CA" \
      -keyout "${CA_DIR}/ca.key" -out "${CA_DIR}/ca.crt" 2>/dev/null
    chmod 600 "${CA_DIR}/ca.key"
    log "CA del laboratorio creada en ${CA_DIR}/ca.crt"
  fi
  if [[ ! -f "${CA_DIR}/repo.crt" ]]; then
    openssl req -newkey rsa:2048 -nodes -subj "/CN=repo.${UDEMY_DOMAIN}" \
      -keyout "${CA_DIR}/repo.key" -out "${CA_DIR}/repo.csr" 2>/dev/null
    printf 'subjectAltName=DNS:repo.%s,DNS:server.%s,DNS:classroom.%s,IP:%s\n' \
      "${UDEMY_DOMAIN}" "${UDEMY_DOMAIN}" "${DOMAIN}" "${CLASSROOM_IP}" > "${CA_DIR}/repo.ext"
    openssl x509 -req -in "${CA_DIR}/repo.csr" -CA "${CA_DIR}/ca.crt" -CAkey "${CA_DIR}/ca.key" \
      -CAcreateserial -days 3650 -extfile "${CA_DIR}/repo.ext" -out "${CA_DIR}/repo.crt" 2>/dev/null
    chmod 600 "${CA_DIR}/repo.key"
  fi
}

# ---------------------------------------------------------------------
fetch_iso() {
  if [[ -s "${ISO_FILE}" ]]; then
    log "ISO ya presente: ${ISO_FILE}"
  else
    local url ok=0
    for url in ${ISO_URLS}; do
      log "Descargando ISO (~9 GB, paciencia): ${url}"
      if wget -c --progress=dot:giga -O "${ISO_FILE}.part" "${url}"; then
        mv "${ISO_FILE}.part" "${ISO_FILE}"; ok=1; break
      fi
      warn "Falló ${url}"
    done
    (( ok )) || die "No pude descargar la ISO. Bajala a mano y copiala a ${ISO_FILE}"
  fi
  chmod 644 "${ISO_FILE}"

  log "Publicando la ISO como repositorio HTTP (BaseOS / AppStream)..."
  if ! grep -q " ${REPO_MNT} " /etc/fstab; then
    echo "${ISO_FILE} ${REPO_MNT} iso9660 loop,ro,nofail 0 0" >> /etc/fstab
  fi
  systemctl daemon-reload
  mountpoint -q "${REPO_MNT}" || mount "${REPO_MNT}"
  [[ -d "${REPO_MNT}/BaseOS" && -d "${REPO_MNT}/AppStream" ]] || die "La ISO no tiene BaseOS/AppStream. ¿Es la DVD ISO (no la boot/minimal)?"
  local key; key=$(find "${REPO_MNT}" -maxdepth 1 -name 'RPM-GPG-KEY-*' | sort | head -1 || true)
  if [[ -n "$key" ]]; then cp -f "$key" "${WWW_DIR}/RPM-GPG-KEY-lab"; else warn "No encontré llave GPG en la ISO."; fi
}

# ---------------------------------------------------------------------
setup_network() {
  if virsh net-info "${NET_NAME}" &>/dev/null; then
    if virsh net-dumpxml "${NET_NAME}" | grep -q "address='${CLASSROOM_IP}'" \
       && virsh net-dumpxml "${NET_NAME}" | grep -q "repo.${UDEMY_DOMAIN}"; then
      log "Red libvirt '${NET_NAME}' ya existe."
    else
      local n
      for n in node1 node2; do
        [[ "$(virsh domstate "$n" 2>/dev/null)" == running ]] && die "La red '${NET_NAME}' cambió de diseño: apagá las VMs (sudo lab finish) y volvé a correr el instalador."
      done
      warn "La red '${NET_NAME}' tiene el diseño anterior: la recreo."
      virsh net-destroy "${NET_NAME}" >/dev/null 2>&1 || true
      virsh net-undefine "${NET_NAME}" >/dev/null
    fi
  fi
  if ! virsh net-info "${NET_NAME}" &>/dev/null; then
    log "Creando red libvirt '${NET_NAME}' (${NET_CIDR}, NAT, gateway ${CLASSROOM_IP}, DHCP ${DHCP_START}-${DHCP_END})..."
    local xml; xml=$(mktemp)
    cat > "$xml" <<EOF
<network>
  <name>${NET_NAME}</name>
  <forward mode='nat'/>
  <bridge name='${NET_BRIDGE}' stp='on' delay='0'/>
  <domain name='${DOMAIN}' localOnly='yes'/>
  <dns>
    <host ip='${CLASSROOM_IP}'><hostname>classroom.${DOMAIN}</hostname><hostname>classroom</hostname><hostname>server.${UDEMY_DOMAIN}</hostname><hostname>repo.${UDEMY_DOMAIN}</hostname></host>
    <host ip='${NODE1_IP}'><hostname>node1.${DOMAIN}</hostname><hostname>node1</hostname></host>
    <host ip='${NODE1_UDEMY_IP}'><hostname>rhel-node1.${UDEMY_DOMAIN}</hostname><hostname>rhel-node1</hostname></host>
    <host ip='${NODE2_IP}'><hostname>node2.${DOMAIN}</hostname><hostname>node2</hostname><hostname>rhel-node2.${UDEMY_DOMAIN}</hostname><hostname>rhel-node2</hostname></host>
  </dns>
  <ip address='${CLASSROOM_IP}' netmask='255.255.255.0'>
    <dhcp><range start='${DHCP_START}' end='${DHCP_END}'/></dhcp>
  </ip>
</network>
EOF
    virsh net-define "$xml" && rm -f "$xml"
  fi
  virsh net-autostart "${NET_NAME}" >/dev/null
  virsh net-info "${NET_NAME}" | grep -q 'Active:.*yes' || virsh net-start "${NET_NAME}"

  sed -i '/# rhcsa-lab$/d' /etc/hosts
  cat >> /etc/hosts <<EOF
${NODE1_IP} node1.${DOMAIN} node1 # rhcsa-lab
${NODE1_UDEMY_IP} rhel-node1.${UDEMY_DOMAIN} rhel-node1 # rhcsa-lab
${NODE2_IP} node2.${DOMAIN} node2 rhel-node2.${UDEMY_DOMAIN} rhel-node2 # rhcsa-lab
EOF

  setup_forward_fw

  if command -v ufw &>/dev/null && ufw status | grep -q 'Status: active'; then
    log "ufw activo: permitiendo tráfico desde la red del laboratorio y Tailscale"
    ufw allow in on "${NET_BRIDGE}" >/dev/null
    ufw allow in on tailscale0 >/dev/null
  fi
}

# ---------------------------------------------------------------------
# Docker deja la política FORWARD en DROP (iptables-nft). Como cada cadena base
# de nftables decide por separado, eso bloquea la salida NAT de las VMs aunque
# libvirt las permita en su propia tabla. Se abre solo el bridge del laboratorio
# en DOCKER-USER (Docker nunca vacía esa cadena) y se repite en cada arranque.
setup_forward_fw() {
  log "Permitiendo el reenvío del bridge ${NET_BRIDGE} frente a la política DROP de Docker..."
  cat > /usr/local/sbin/rhcsa-lab-fw <<EOF
#!/bin/sh
# rhcsa-lab: deja pasar el tráfico de ${NET_BRIDGE} aunque Docker ponga FORWARD en DROP
BR=${NET_BRIDGE}
iptables -n -L DOCKER-USER >/dev/null 2>&1 || exit 0
iptables -C DOCKER-USER -o "\$BR" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null ||
  iptables -I DOCKER-USER -o "\$BR" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
iptables -C DOCKER-USER -i "\$BR" -j ACCEPT 2>/dev/null ||
  iptables -I DOCKER-USER -i "\$BR" -j ACCEPT
exit 0
EOF
  chmod 755 /usr/local/sbin/rhcsa-lab-fw
  cat > /etc/systemd/system/rhcsa-lab-fw.service <<'EOF'
[Unit]
Description=rhcsa-lab: permitir reenvío del bridge del laboratorio (Docker FORWARD DROP)
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/rhcsa-lab-fw
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
  # docker.service lo vuelve a aplicar si Docker se reinicia
  install -d /etc/systemd/system/docker.service.d
  printf '[Service]\nExecStartPost=-/usr/local/sbin/rhcsa-lab-fw\n' > /etc/systemd/system/docker.service.d/rhcsa-lab.conf
  systemctl daemon-reload
  systemctl enable rhcsa-lab-fw.service >/dev/null
  /usr/local/sbin/rhcsa-lab-fw
}

# ---------------------------------------------------------------------
setup_http() {
  log "Configurando nginx (repo, archivos y portal de exámenes)..."
  if ss -ltnp | grep -E ':80\s' | grep -vq nginx; then
    die "El puerto 80 ya está en uso por otro servicio. Liberalo o editá setup_http()."
  fi
  install -d -m 755 "${WWW_DIR}/files"
  cat > /etc/nginx/sites-available/rhcsa-lab <<EOF
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    root ${WWW_DIR};
    autoindex on;

    allow 127.0.0.1;
    allow ${NET_CIDR};
    allow 100.64.0.0/10;          # Tailscale IPv4
    allow fd7a:115c:a1e0::/48;    # Tailscale IPv6
    deny all;

    location /examenes/ {
        alias ${LAB_HOME}/examenes/;
        autoindex on;
        types { }
        default_type "text/plain; charset=utf-8";
    }
    location /reportes/ {
        alias ${DATA_DIR}/reports/;
        autoindex on;
        types { }
        default_type "text/plain; charset=utf-8";
    }
    location /rhel9_10/ {
        alias ${REPO_MNT}/;
        autoindex on;
    }
}

# repo.${UDEMY_DOMAIN} por HTTPS (Mock Exam 1: https://repo.${UDEMY_DOMAIN}/rhel9_10/BaseOS)
server {
    listen 443 ssl;
    server_name repo.${UDEMY_DOMAIN} server.${UDEMY_DOMAIN} classroom.${DOMAIN};
    ssl_certificate     ${CA_DIR}/repo.crt;
    ssl_certificate_key ${CA_DIR}/repo.key;
    allow ${NET_CIDR};
    deny all;
    location /rhel9_10/ {
        alias ${REPO_MNT}/;
        autoindex on;
    }
    location /repo/ {
        alias ${REPO_MNT}/;
        autoindex on;
    }
}
EOF
  rm -f /etc/nginx/sites-enabled/default
  ln -sf /etc/nginx/sites-available/rhcsa-lab /etc/nginx/sites-enabled/rhcsa-lab
  nginx -t
  systemctl enable nginx >/dev/null
  systemctl restart nginx
}

# ---------------------------------------------------------------------
setup_nfs() {
  log "Configurando NFS (homes de remoteuser1/2 para autofs)..."
  install -d -m 755 /rhome
  local n
  for n in 1 2; do
    install -d -m 700 -o 200${n} -g 200${n} "/rhome/remoteuser${n}"
    echo "Bienvenido remoteuser${n}: si ves este archivo, autofs funciona." > "/rhome/remoteuser${n}/LEEME.txt"
    chown 200${n}:200${n} "/rhome/remoteuser${n}/LEEME.txt"
  done
  install -d -m 777 /exports/share
  echo "Recurso compartido NFS de classroom" > /exports/share/info.txt
  # Mock Exam 1 (Udemy): server.example.com:/exports/home/{john,mary}
  local u
  for u in john mary; do
    install -d -m 755 "/exports/home/${u}"
    echo "${u^}'s Home Directory" > "/exports/home/${u}/file1.txt"
    chmod 644 "/exports/home/${u}/file1.txt"
  done
  sed -i '/# rhcsa-lab$/d' /etc/exports
  cat >> /etc/exports <<EOF
/rhome         ${NET_CIDR}(rw,sync,no_subtree_check) # rhcsa-lab
/exports/share ${NET_CIDR}(rw,sync,no_subtree_check) # rhcsa-lab
/exports/home  ${NET_CIDR}(rw,sync,no_subtree_check) # rhcsa-lab
EOF
  systemctl enable --now nfs-server >/dev/null
  exportfs -ra
}

# ---------------------------------------------------------------------
setup_chrony() {
  log "Configurando chrony del host como servidor NTP para ${NET_CIDR}..."
  local conf="/etc/chrony/conf.d/rhcsa-lab.conf"
  if [[ -d /etc/chrony/conf.d ]] && grep -q '^confdir /etc/chrony/conf.d' /etc/chrony/chrony.conf; then
    printf 'allow %s\nlocal stratum 10\n' "${NET_CIDR}" > "$conf"
  else
    sed -i '/# rhcsa-lab$/d' /etc/chrony/chrony.conf
    printf 'allow %s # rhcsa-lab\nlocal stratum 10 # rhcsa-lab\n' "${NET_CIDR}" >> /etc/chrony/chrony.conf
  fi
  systemctl enable chrony >/dev/null
  systemctl restart chrony
}

# ---------------------------------------------------------------------
setup_cockpit() {
  log "Cockpit escuchando solo en ${HOST_ACCESS_IP}:9090 ..."
  install -d /etc/systemd/system/cockpit.socket.d
  cat > /etc/systemd/system/cockpit.socket.d/listen.conf <<EOF
[Socket]
ListenStream=
ListenStream=${HOST_ACCESS_IP}:9090
FreeBind=yes
EOF
  systemctl daemon-reload
  systemctl enable cockpit.socket >/dev/null
  systemctl restart cockpit.socket
}

# ---------------------------------------------------------------------
install_lab_files() {
  log "Copiando exámenes, evaluador y comando 'lab' a ${LAB_HOME} ..."
  rsync -a --delete --exclude '.git' "${SRC_DIR}/" "${LAB_HOME}/" 2>/dev/null || cp -a "${SRC_DIR}/." "${LAB_HOME}/"
  chmod 755 "${LAB_HOME}/bin/lab" "${LAB_HOME}"/graders/*.sh
  ln -sf "${LAB_HOME}/bin/lab" /usr/local/bin/lab
}

# ---------------------------------------------------------------------
detect_os_variant() {
  local v
  for v in almalinux10 rhel10.0 almalinux9 rhel9.0 centos-stream10 centos-stream9 rhel8.0 linux2024 linux2022 linux2020; do
    if osinfo-query os "short-id=${v}" 2>/dev/null | grep -qw "${v}"; then echo "$v"; return; fi
  done
  echo "generic"
}

render_ks() {   # $1=node  $2=hash
  local node=$1
  export ROOT_HASH=$2 KEYMAP TIMEZONE CLASSROOM_IP DOMAIN NODE2_IP UDEMY_DOMAIN NODE1_IP NODE1_UDEMY_IP
  GRADER_PUBKEY=$(cat "${GRADER_KEY}.pub"); export GRADER_PUBKEY
  LAB_CA_PEM=$(cat "${CA_DIR}/ca.crt"); export LAB_CA_PEM
  envsubst '${ROOT_HASH} ${KEYMAP} ${TIMEZONE} ${CLASSROOM_IP} ${DOMAIN} ${NODE2_IP} ${GRADER_PUBKEY} ${UDEMY_DOMAIN} ${NODE1_IP} ${NODE1_UDEMY_IP} ${LAB_CA_PEM}' \
    < "${SRC_DIR}/kickstart/${node}.ks.tpl" > "${DATA_DIR}/${node}.ks"
  chmod 600 "${DATA_DIR}/${node}.ks"
}

create_vm() {   # $1=node  $2..=discos extra en GB
  local node=$1; shift
  local osv; osv=$(detect_os_variant)
  local disks=(--disk "path=${IMG_DIR}/rhcsa-${node}.qcow2,size=${VM_DISK_GB},format=qcow2,bus=virtio")
  local letter=b size
  for size in "$@"; do
    disks+=(--disk "path=${IMG_DIR}/rhcsa-${node}-vd${letter}.qcow2,size=${size},format=qcow2,bus=virtio")
    letter=$(echo "$letter" | tr 'a-y' 'b-z')
  done
  log "Instalando ${node} (os-variant=${osv}) — tarda 10-20 min; podés mirar con: sudo virsh console ${node}"
  virt-install --name "${node}" --memory "${VM_RAM_MB}" --vcpus "${VM_CPUS}" --cpu host-passthrough \
    --os-variant "${osv}" "${disks[@]}" \
    --network "network=${NET_NAME},model=virtio" \
    --graphics vnc,listen=127.0.0.1 --video virtio \
    --console pty,target_type=serial \
    --location "${ISO_FILE}" \
    --initrd-inject "${DATA_DIR}/${node}.ks" \
    --extra-args "inst.ks=file:/${node}.ks inst.text console=tty0 console=ttyS0,115200n8" \
    --noautoconsole --noreboot --wait -1
}

wait_shutoff() {   # espera a que el primer arranque prepare los escenarios y apague
  local node=$1 i
  for i in $(seq 1 120); do
    [[ "$(virsh domstate "$node" 2>/dev/null)" == "shut off" ]] && return 0
    sleep 10
  done
  die "${node} no se apagó tras el primer arranque (revisá: sudo virsh console ${node})"
}

setup_vms() {
  # Crea solo las VMs que faltan (permite retomar una instalación interrumpida).
  local node node2_pw pending=()
  for node in node1 node2; do
    if virsh dominfo "$node" &>/dev/null; then
      warn "La VM ${node} ya existe: no la recreo. Para recrearla: sudo lab destroy && sudo ./install.sh --vms"
      continue
    fi
    case "$node" in
      node1)
        render_ks node1 "$(openssl passwd -6 "${NODE1_ROOT_PW}")"
        create_vm node1 ;;
      node2)
        node2_pw=$(openssl rand -base64 18 | tr -dc 'A-Za-z0-9' | head -c 16)
        echo "${node2_pw}" > "${SECRETS_DIR}/node2-root-inicial"; chmod 600 "${SECRETS_DIR}/node2-root-inicial"
        render_ks node2 "$(openssl passwd -6 "${node2_pw}")"
        create_vm node2 "${NODE2_VDB_GB}" "${NODE2_VDC_GB}" ;;
    esac
  done

  # Primer arranque + snapshot solo donde todavía no hay snapshot 'base'
  for node in node1 node2; do
    virsh snapshot-info "$node" base &>/dev/null || pending+=("$node")
  done
  if (( ${#pending[@]} == 0 )); then
    log "node1 y node2 ya tienen el snapshot 'base'."
    return
  fi
  log "Primer arranque de ${pending[*]}: preparando escenarios (las VMs se apagan solas)..."
  for node in "${pending[@]}"; do virsh start "$node" >/dev/null; done
  for node in "${pending[@]}"; do wait_shutoff "$node"; done
  for node in "${pending[@]}"; do
    virsh snapshot-create-as --domain "$node" --name base \
      --description "Estado inicial del examen" --atomic >/dev/null
  done
  log "Snapshot 'base' creado en ${pending[*]}."
}

# ---------------------------------------------------------------------
summary() {
  cat <<EOF

${c_ok}=====================  LABORATORIO LISTO  =====================${c_end}
 Desde tu equipo:
   Consola gráfica de las VMs : https://${HOST_ACCESS_IP}:9090  (Cockpit > Máquinas virtuales)
   Enunciados de examen       : http://${HOST_ACCESS_IP}/examenes/
   SSH al host                : ssh <tu-usuario>@${HOST_ACCESS_IP}

 En el host:
   sudo lab start examen1     # revierte a 'base', enciende node1/node2, inicia cronómetro
   sudo lab console node1     # consola serie (salir: Ctrl+])
   sudo lab grade             # corrige el examen en curso
   sudo lab finish            # apaga las VMs
${c_ok}===============================================================${c_end}
EOF
}

main() {
  local mode=${1:-all}
  preflight
  case "$mode" in
    all)    install_packages; prepare_dirs_and_keys; fetch_iso; setup_network; setup_http
            setup_nfs; setup_chrony; setup_cockpit; install_lab_files; setup_vms; summary ;;
    --host) install_packages; prepare_dirs_and_keys; fetch_iso; setup_network; setup_http
            setup_nfs; setup_chrony; setup_cockpit; install_lab_files; summary ;;
    --vms)  prepare_dirs_and_keys; install_lab_files; setup_vms; summary ;;
    *)      die "Opción desconocida: $mode" ;;
  esac
}
main "$@"
