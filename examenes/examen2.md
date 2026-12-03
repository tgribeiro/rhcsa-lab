RHCSA EX200 — EXAMEN SIMULADO 2  (RHEL 10 / AlmaLinux 10)
==========================================================

Tiempo: 3 horas  ·  Puntaje: 300  ·  Aprobación: 210

INFORMACIÓN DEL ENTORNO
-----------------------
  classroom.lab.example.com  172.25.250.1   repositorios, NFS, NTP y DNS
  node1.lab.example.com      172.25.250.11    (arranca con IP por DHCP)
  node2.lab.example.com      172.25.250.12

  Contraseña de root de node1: redhat
  La contraseña de root de node2 es desconocida.

  Repositorios disponibles:
    http://classroom.lab.example.com/repo/BaseOS
    http://classroom.lab.example.com/repo/AppStream
    Llave GPG: http://classroom.lab.example.com/RPM-GPG-KEY-lab

REGLAS
------
  * Todo debe sobrevivir a un reinicio (el evaluador reinicia ambos nodos).
  * SELinux debe quedar en modo enforcing.
  * Contraseña para todos los usuarios que crees: flectrag


================================ NODE1 ================================

 1. (20) Configurá la red de node1 desde la consola:
         Hostname:  node1.lab.example.com
         IPv4:      172.25.250.11/24   Gateway: 172.25.250.1
         DNS:       172.25.250.1
         IPv6:      fd00:250::11/64    (adicional, en la misma conexión)

 2. (14) Configurá los repositorios BaseOS y AppStream de classroom con
         verificación GPG.

 3. (20) Configurá httpd en node1 para que escuche en el puerto 8088 y sirva
         el contenido existente de /srv/web (DocumentRoot). Debe ser accesible
         desde classroom y arrancar al iniciar el sistema. Los contextos
         SELinux deben ser persistentes (que sobrevivan a un restorecon).

 4. (14) Creá el grupo devops con GID 4000 y los usuarios:
         - ana, UID 4001, con devops como grupo secundario
         - luis, con devops como grupo secundario
         - guest1, sin shell interactiva

 5. (10) Creá el directorio /srv/devops:
         - Propietario root, grupo devops
         - rwx para el propietario y el grupo; nada para otros
         - Los archivos nuevos heredan el grupo devops
         - Cada usuario solo puede borrar sus propios archivos

 6. (8)  El usuario ana debe ejecutar `/usr/bin/date >> /tmp/ana-date.log`
         cada 5 minutos, de lunes a viernes.

 7. (14) Creá cleanup.service, que borre los archivos *.tmp de /tmp, y
         cleanup.timer, que lo ejecute todos los días a las 02:30.
         El timer debe estar habilitado y activo.

 8. (8)  Configurá node1 como cliente NTP de classroom.lab.example.com.

 9. (20) Los usuarios remoteuser1 y remoteuser2 tienen su home en
         /rhome/<usuario>. Configurá autofs con un mapa COMODÍN para que
         cualquier /rhome/<usuario> se monte desde
         classroom.lab.example.com:/rhome/<usuario> en lectura/escritura.

10. (10) Copiá a /root/tomfiles/ todos los archivos regulares del usuario tom.

11. (8)  Guardá en /root/seven.txt las líneas de /opt/rhcsa/palabras.txt que
         contengan "seven" sin distinguir mayúsculas, en el orden original.

12. (8)  Creá /root/etc-backup.tar.gz: un tar de /etc comprimido con gzip.

13. (12) Escribí /usr/local/bin/sysinfo que:
         - sin argumentos imprima exactamente dos líneas:
               Hostname: <nombre del host>
               Kernel: <versión del kernel, como uname -r>
           y termine con código 0;
         - si recibe cualquier argumento, imprima un mensaje de uso y termine
           con código 1.

14. (10) Los miembros de devops deben poder ejecutar /usr/bin/systemctl como
         root mediante sudo sin contraseña. No les des sudo para todo.

15. (6)  La contraseña de luis debe vencer cada 60 días.

16. (10) Creá:
         - /root/hosts-link, enlace simbólico a /etc/hosts
         - /root/fstab-hard, enlace duro a /etc/fstab

17. (8)  Instalá Flatpak y agregá el remoto de sistema "flathub":
             https://dl.flathub.org/repo/flathub.flatpakrepo


================================ NODE2 ================================

18. (24) Reseteá la contraseña de root de node2 a: flectrag

19. (8)  Configurá los mismos repositorios en node2.

20. (18) Redimensioná el LV "vo" (VG "myvg", en /reports) a un tamaño entre
         300 MiB y 330 MiB sin perder datos. Si el VG no tiene espacio
         suficiente, extendelo con espacio de /dev/vdc.

21. (16) Agregá una partición swap de 750 MiB en /dev/vdc, persistente.
         La swap existente debe seguir activa.

22. (18) Creá el VG "appvg" con extents de 8 MiB y el LV "applv" de 60
         extents, formateado en xfs y montado de forma persistente en /app.

23. (8)  Configurá el perfil de tuned throughput-performance.

24. (8)  Agregá el parámetro de kernel audit_backlog_limit=8192 de forma
         persistente para todos los kernels instalados.


========================= BONO (no suma puntos) ========================

B1. Tema de RH134 que ya no figura en los objetivos del EX200 v10, pero está
    en tus apuntes: como el usuario podmgr (contraseña flectrag), ejecutá un
    contenedor rootless llamado "webapp" con la imagen
        registry.access.redhat.com/ubi9/httpd-24
    publicando el puerto 8080 del host en el 8080 del contenedor y montando
    /home/podmgr/html en /var/www/html. index.html debe contener PODMAN-OK.
    Debe iniciar al arrancar node1 aunque podmgr no haya iniciado sesión
    (servicio de usuario systemd/Quadlet + linger).

                                   FIN
