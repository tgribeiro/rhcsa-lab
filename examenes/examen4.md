RHCSA EX200 — EXAMEN SIMULADO 4  (RHEL 10 / AlmaLinux 10)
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
  * El examen parte del snapshot base del laboratorio.
  * Todo debe sobrevivir a un reinicio (el evaluador reinicia ambos nodos).
  * SELinux debe quedar en modo enforcing en ambos nodos.
  * Contraseña para todos los usuarios que crees: atenea


================================ NODE1 ================================

 1. (20) Configurá la red estática de node1 desde la consola:
         Hostname:           node1.lab.example.com
         IPv4:               172.25.250.11/24
         Gateway:            172.25.250.1
         DNS:                172.25.250.1
         Dominio de búsqueda: lab.example.com

 2. (10) Configurá BaseOS y AppStream de classroom con verificación GPG
         habilitada y con la llave indicada.

 3. (16) Configurá httpd para servir un index.html con el texto
         RHCSA-WEB-85-OK en el puerto 85. Debe responder desde classroom
         y arrancar automáticamente al iniciar node1.

 4. (14) Creá el grupo finance con GID 5000 y los usuarios:
         - russ, UID 5001, con finance como grupo primario
         - kate, con finance como grupo secundario
         - bob, sin shell interactiva

 5. (8)  Creá /srv/finance con grupo propietario finance. Otorgá rwx al
         propietario y al grupo, activá SGID y sticky y dejá a otros sin acceso.

 6. (16) Configurá autofs con un mapa indirecto en /homes. Al acceder a
         /homes/remote debe montarse classroom:/exports/share en
         lectura/escritura. Usá un tiempo de espera de 60 segundos y
         habilitá el servicio al arranque.

 7. (8)  Programá en el crontab de kate el comando
             logger "EX200 mock3"
         todos los días a las 12:30.

 8. (12) Copiá /etc/fstab a /var/tmp/fstab, con propietario y grupo root.
         Configurá las ACL para dar lectura y escritura a russ, ningún
         permiso a kate y solo lectura a otros.

 9. (8)  Configurá node1 como cliente NTP de classroom.lab.example.com.

10. (10) Copiá a /root/sizefiles los archivos regulares de /usr/share/doc
         que coincidan con los criterios -size +30k -size -50k de find.
         Conservá los atributos de los archivos.

11. (8)  Quitá el parámetro crashkernel de todos los kernels instalados.
         Debe quedar ausente de los argumentos de arranque al reiniciar.

12. (6)  Creá /root/log-backup.tar.gz, un tar de /var/log comprimido con gzip.

13. (6)  Definí PASS_MAX_DAYS en 60 y PASS_MIN_LEN en 9 en /etc/login.defs.

14. (10) Permití que russ ejecute cualquier comando mediante sudo. Dale al
         grupo finance acceso con sudo sin contraseña únicamente a
         /usr/bin/systemctl.

15. (8)  Hacé que al iniciar sesión kate vea el mensaje Bienvenida al EX200.
         El mensaje debe aparecer solo en la sesión de kate.

16. (12) Creá también el usuario russ en node2. Desde node1, russ debe
         poder conectarse por SSH a russ@node2 sin contraseña. Usá scp
         como russ en node1 para copiar /etc/hosts a
         node2:/home/russ/hosts-node1.

17. (6)  Programá con at, como kate, la ejecución única de /usr/bin/date
         para mañana a las 09:00.

18. (6)  Activá de forma persistente el booleano SELinux httpd_enable_homedirs.

19. (8)  Instalá Flatpak y agregá el remoto flathub a nivel de usuario
         para kate:
             https://dl.flathub.org/repo/flathub.flatpakrepo


================================ NODE2 ================================

20. (24) Reseteá la contraseña de root de node2 a: atenea

21. (8)  Configurá los mismos repositorios BaseOS y AppStream en node2,
         con verificación GPG.

22. (18) Creá una partición de 512 MiB en /dev/vdc, inicializala como PV
         y agregala a myvg. Ampliá el LV myvg/vo, montado en /reports,
         a exactamente 85 extents. Ampliá también el sistema de archivos
         sin perder los datos existentes.

23. (18) Creá el VG datavg en una partición nueva de /dev/vdc, con extents
         de 16 MiB. Creá el LV datalv de 20 extents, formatealo como ext4
         y montalo de forma persistente en /mnt/data.

24. (12) Agregá una partición swap de 512 MiB en /dev/vdc, activa al
         arranque. Conservá la swap existente.

25. (8)  Activá el perfil de tuned recomendado para node2.

26. (10) Hacé que el journal de systemd sea persistente entre reinicios.

27. (10) Creá backup.service para guardar un tar de /etc en /root y
         backup.timer para ejecutarlo todos los días a la 01:00. El timer
         debe estar habilitado y activo, con Persistent=true.

                                   FIN
