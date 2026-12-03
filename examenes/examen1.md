RHCSA EX200 — EXAMEN SIMULADO 1  (RHEL 10 / AlmaLinux 10)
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
  * Todo lo que configures debe sobrevivir a un reinicio: el evaluador
    reinicia ambos nodos antes de corregir.
  * SELinux debe quedar en modo enforcing en los dos nodos.
  * Si un nodo no arranca tras el reinicio, sus tareas valen 0.
  * Contraseña para todos los usuarios que crees: trootent


================================ NODE1 ================================

 1. (20) Configurá la red de node1 desde la consola:
         Hostname:     node1.lab.example.com
         IP:           172.25.250.11/24
         Gateway:      172.25.250.1
         DNS:          172.25.250.1

 2. (14) Configurá node1 para usar los repositorios BaseOS y AppStream de
         classroom, con verificación GPG habilitada usando la llave indicada.

 3. (20) Hay un servidor web httpd en node1 que debe servir el contenido
         existente de /var/www/html en el puerto 82. Corregí lo necesario para
         que http://node1.lab.example.com:82 funcione desde classroom y que
         el servicio arranque solo al iniciar el sistema. No cambies el
         contenido del index.html ni desactives SELinux.

 4. (14) Creá el grupo sysadms y los usuarios:
         - natasha y harry, con sysadms como grupo secundario
         - sarah, sin shell interactiva y sin pertenecer a sysadms

 5. (10) Creá el directorio colaborativo /common/admin:
         - Grupo propietario: sysadms
         - Lectura, escritura y acceso para sysadms; sin acceso para otros
         - Los archivos creados dentro heredan automáticamente el grupo sysadms

 6. (8)  El usuario natasha debe ejecutar todos los días a las 14:23:
             /usr/bin/logger "EX200 in progress"

 7. (14) Creá un servicio disk-report.service que guarde la salida de
         `df -h` en /root/disk-report.txt, y un timer disk-report.timer que lo
         ejecute todos los días a las 03:00. El timer debe estar habilitado
         y activo.

 8. (8)  Configurá node1 como cliente NTP de classroom.lab.example.com.

 9. (18) remoteuser1 existe en node1 con home /rhome/remoteuser1. Configurá
         autofs para que ese home se monte automáticamente (lectura/escritura)
         desde classroom.lab.example.com:/rhome/remoteuser1.

10. (6)  Creá el usuario alex con UID 3456.

11. (10) Encontrá todos los archivos regulares cuyo propietario es jacques y
         copialos a /root/findfiles/ (el directorio debe existir).

12. (8)  Guardá en /root/lines.txt todas las líneas de /opt/rhcsa/palabras.txt
         que contengan la cadena "ich", en el orden original.

13. (8)  Creá /root/backup.tar.bz2: un archivo tar de /usr/local comprimido
         con bzip2.

14. (12) Escribí el script /usr/local/bin/mysearch que busque en /usr todos los
         archivos regulares de menos de 10 KiB con el bit SGID activo y guarde
         la lista (rutas completas) en /root/myfiles.txt. Debe ser ejecutable.

15. (10) Los miembros de sysadms deben poder ejecutar cualquier comando con
         sudo sin que se les pida contraseña.

16. (8)  Los archivos que cree natasha deben tener por defecto permisos de
         lectura y escritura solo para ella (rw-------) y sus directorios
         rwx------.

17. (6)  Las contraseñas de los usuarios nuevos deben vencer a los 20 días.

18. (6)  Instalá Flatpak y agregá a nivel de sistema el remoto "flathub":
             https://dl.flathub.org/repo/flathub.flatpakrepo
         (node1 tiene salida a Internet por NAT.)


================================ NODE2 ================================

19. (24) Reseteá la contraseña de root de node2 a: trootent

20. (8)  Configurá node2 para usar los mismos repositorios BaseOS y AppStream.

21. (18) Redimensioná el volumen lógico "vo" (grupo "myvg", montado en
         /reports) a un tamaño entre 230 MiB y 260 MiB, sin perder datos.

22. (16) Agregá una partición swap de 512 MiB en /dev/vdc, activa al arranque.
         La swap existente debe seguir activa.

23. (18) Creá el grupo de volúmenes "datavg" con extents de 16 MiB y el volumen
         lógico "datalv" de 40 extents, con ext4, montado de forma persistente
         en /mnt/data. Usá espacio libre de /dev/vdc.

24. (8)  Aplicá el perfil de tuned recomendado para node2.

25. (8)  Hacé que el journal de systemd sea persistente entre reinicios.

                                   FIN
