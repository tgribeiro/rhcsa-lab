# Laboratorio RHCSA EX200 — node1 / node2 sobre Ubuntu Server

Entorno de práctica que replica el esquema del examen y el del Mock Exam 1 del
curso de Udemy: dos VMs **node1** y **node2** con RHEL 10 compatible
(AlmaLinux 10), el host como servidor (repositorios, NFS, NTP y DNS) y un
comando `lab` para iniciar, corregir y reiniciar exámenes. Se resuelve como el
examen real: desde la consola de cada nodo, con las credenciales que da cada
enunciado.

```
 Tu equipo                           Host Ubuntu Server (KVM)
 ┌──────────────────────┐            ┌─────────────────────────────────────────┐
 │ Navegador:           │  LAN o     │ Cockpit :9090  (consolas de las VMs)    │
 │  https://HOST:9090 ──┼─Tailscale─►│ nginx   :80/:443 (/examenes, repos)     │
 │  http://HOST/examenes│            │ comando  lab   (start / grade / finish) │
 │ Terminal:            │            │                                         │
 │  ssh <usuario>@HOST  │            │  red "rhcsa" 172.25.250.0/24 (NAT)      │
 └──────────────────────┘            │  ├─ .1   el host = gateway, DNS, NTP,   │
                                     │  │     server.example.com (NFS),        │
                                     │  │     repo.example.com (HTTPS),        │
                                     │  │     classroom.lab.example.com        │
                                     │  ├─ DHCP .100-.199 → node1 al inicio    │
                                     │  │     (.11 en examen1/2/4, .50 en el 3)│
                                     │  └─ .12  node2 (root desconocido,       │
                                     │          discos vdb + vdc extra)        │
                                     └─────────────────────────────────────────┘
```

## Requisitos del PC Ubuntu

| Recurso | Mínimo | Comentario |
|---|---|---|
| CPU | VT-x/AMD-V activado en BIOS | con AVX2 usa AlmaLinux x86_64; sin AVX2 usa la variante x86_64_v2 |
| RAM | 8 GB | 2 GB por VM (ajustable en `config.env`) |
| Disco libre en /var/lib | 35 GB | ISO DVD ~9-10 GB + discos de VMs |
| SO | Ubuntu Server 22.04, 24.04 o 26.04 | Tailscale opcional (26.04: sudo-rs, libvirt 12, Docker con FORWARD DROP resuelto por `rhcsa-lab-fw`) |
| Puertos libres | 80, 443 y 9090 | nginx (portal y repos) y Cockpit |

## Instalación (una sola vez)

En el host Ubuntu:

```bash
git clone <url-de-este-repo> rhcsa-lab && cd rhcsa-lab
# Opcional: personalizá sin tocar config.env (este archivo no se versiona)
cat > config.local.env <<'EOF'
KEYMAP="latam"
TIMEZONE="America/Argentina/Buenos_Aires"
EOF
sudo bash install.sh
```

El instalador:
1. Instala KVM/libvirt, Cockpit + cockpit-machines, nginx, NFS y chrony.
2. Descarga la DVD ISO de AlmaLinux 10 y la publica como repo en `http://classroom.lab.example.com/repo/{BaseOS,AppStream}` y `https://repo.example.com/rhel9_10/{BaseOS,AppStream}` (CA propia del lab, en la que confían los nodos).
3. Crea la red libvirt `rhcsa` (172.25.250.0/24, gateway .1, DHCP .100-.199, DNS de `lab.example.com` y `example.com`).
4. Exporta por NFS `/rhome/remoteuser{1,2}`, `/exports/share` y `/exports/home/{john,mary}`, y hace de servidor NTP.
5. Instala node1 y node2 por kickstart, prepara los escenarios (web rota, LV a redimensionar, tuned incorrecto, etc.) y toma el snapshot **base**.

Tarda unos 30-60 minutos, la mayor parte en la descarga de la ISO.
Si preferís **RHEL 10 real**, bajá la DVD ISO desde developers.redhat.com (suscripción gratuita) y dejala en `/var/lib/rhcsa/iso/dvd.iso` antes de correr el instalador.

## Uso diario

```bash
sudo lab start examen1     # revierte a 'base', enciende los nodos, arranca el cronómetro (3 h)
sudo lab status            # estado de las VMs y tiempo restante
sudo lab grade             # reinicia los nodos y corrige (puntaje sobre 300, se aprueba con 210)
sudo lab finish            # apaga las VMs
```

Corrección sin reiniciar (más rápido, para chequeos parciales): `sudo REBOOT=0 lab grade`.

### Cómo trabajar desde tu equipo

`HOST` es la IP del host (la detecta el instalador: Tailscale si existe, si no la de la LAN; la podés fijar con `HOST_ACCESS_IP` en `config.local.env`).

- **Enunciado:** `http://HOST/examenes/examen1.md`
- **Consola de las VMs (como en el examen real):** `https://HOST:9090` → iniciá sesión con tu usuario de Ubuntu → *Acceso administrativo* → *Máquinas virtuales* → node1 / node2 → *Consola*. Desde ahí configurás la red de node1 y hacés el `rd.break` en node2.
- **Consola por terminal (alternativa):** `ssh <usuario>@HOST` y luego `sudo lab console node2`. GRUB también aparece por esta consola serie.
- **SSH directo a los nodos** (una vez que node1 tiene red): adaptá `laptop/ssh_config` y usá `ssh node1` / `ssh node2`.
- **Reportes de corrección:** `http://HOST/reportes/`

## Exámenes incluidos

| Examen | Temas |
|---|---|
| `examen1` | red, repos, httpd en puerto 82 + SELinux, usuarios/grupos, directorio SGID, cron, timer systemd, chrony, autofs, find, grep, tar.bz2, script, sudo, umask, login.defs, Flatpak, reset de root, resize LV, swap, LVM con PE, tuned, journal persistente |
| `examen2` | red IPv4+IPv6, repos, httpd en 8088 con DocumentRoot propio + `semanage fcontext`, usuarios con UID/GID, SGID + sticky, cron L-V, timer, autofs comodín, find, grep -i, tar.gz, script con códigos de salida, sudo limitado, chage, enlaces, Flatpak, reset de root, resize LV, swap, LVM, tuned, parámetro de kernel con grubby; **bono** Podman rootless con Quadlet |
| `examen3` | **Mock Exam 1 de Udemy, preguntas textuales en inglés** (25 preguntas): red con DNS 8.8.8.8 y dominio de búsqueda, repos HTTPS, Apache en 85, usuarios/grupos con UID/GID, SGID y sticky, autofs con timeout, cron, ACL, NTP, find por tamaño, quitar `rhgb quiet`, tar.gz, umask, políticas de contraseña, sudo, script de login, reset de root, LVM por extents + vgextend, swap, tuned, Flatpak, booleano SELinux, journal, SSH con clave + scp, at, timer systemd. Credenciales: las del enunciado |
| `examen4` | mismos temas que el Mock Exam 1 con valores propios (finance, russ, kate...) |

Las soluciones de referencia están en `soluciones/` (no se publican en el portal web).
Para practicar el Mock Exam 1, seguí la [guía de comandos del examen 3](soluciones/examen3-soluciones.md).

## Agregar más exámenes

1. Escribí `examenes/examenN.md`.
2. Copiá `graders/examen1.sh` a `graders/examenN.sh` y cambiá las funciones `tNN` (usá los helpers de `graders/common.sh`: `on`, `pw_ok`, `repos_ok`, `net_ok`, `timer_ok`, `autofs_user_ok`...).
3. `sudo ./install.sh --host` vuelve a copiar los archivos a `/opt/rhcsa-lab`.

Si un escenario necesita algo preparado de antemano en las VMs, agregalo al
kickstart (`kickstart/*.ks.tpl`) y recreá las VMs:
`sudo lab destroy && sudo ./install.sh --vms`.

## Problemas frecuentes

| Síntoma | Solución |
|---|---|
| `install.sh` dice que la CPU no expone VT-x | Activá *Virtualization Technology* en el BIOS. |
| Cockpit no abre en :9090 | `sudo systemctl status cockpit.socket`; Cockpit escucha solo en `HOST_ACCESS_IP`. |
| node1 no aparece en la corrección | El evaluador entra por la IP estática que pide la tarea 1 (.11, o .50 en examen3): es requisito para corregir el resto de node1. |
| Tras resetear root, node2 tarda mucho | Es el re-etiquetado de SELinux por `/.autorelabel`; es normal. |
| Quiero ver la contraseña original de node2 | `sudo cat /var/lib/rhcsa/secrets/node2-root-inicial` |
| Algo quedó roto y quiero empezar de cero | `sudo lab reset` (vuelve al snapshot base). |

## Diferencias con el examen real

- AlmaLinux 10 en vez de RHEL 10 (mismos paquetes y comandos; `subscription-manager` no aplica).
- Los nodos tienen salida a Internet por NAT (necesaria para Flatpak, Podman y time.google.com). En el examen real no.
- server.example.com y repo.example.com están en `/etc/hosts` de los nodos, porque el Mock Exam 1 cambia el DNS a 8.8.8.8.
- El evaluador entra a los nodos con una llave SSH propia (`/root/.ssh/authorized_keys`); no la borres.
- remoteuser1/2 son usuarios locales con UID fijo, no de LDAP.
