RHCSA EX200 — MOCK EXAM 1 (Udemy)
================================

Time: 3 hours  ·  Score: 300 points  ·  Passing score: 210

LAB ENVIRONMENT
---------------
  Network: 172.25.250.0/24 (NAT with Internet access)
  Gateway: 172.25.250.1
  DHCP range: 172.25.250.100–172.25.250.199
  server.example.com / repo.example.com / classroom.lab.example.com:
      172.25.250.1 (lab host)
  Node1: DHCP at the start. The target address is 172.25.250.50
      (rhel-node1.example.com). Root password: redhat.
  Node2: 172.25.250.12 (rhel-node2.example.com). Root password unknown.
      User russ already exists with password russpass.
  Repositories: https://repo.example.com/rhel9_10/BaseOS
                https://repo.example.com/rhel9_10/AppStream

RULES
-----
  * All changes must persist across reboots.
  * SELinux must remain in enforcing mode on both nodes.

================================ NODE1 ================================

 1. (20) Network Configuration
         On Node1, you are logged into a Red Hat Enterprise Linux system.

         Determine the system’s current local network configuration, then configure
         the default network interface ensXXX to meet the following requirements:

         - Configure a static IPv4 address using:

           - An IP address within the same network as the current configuration,
             with a host ID of 50

           - Netmask: 255.255.255.0

           - Default gateway within the same network, with a host ID of 1

         - Configure the system to use the following DNS settings:

           - DNS server: 8.8.8.8

           - DNS search domain: example.local

         - Set the system hostname to:

           - rhel-node1.example.com

         - Ensure the network configuration is persistent across reboots and active
           immediately

 2. (12) Configure DNF/RPM/YUM Repository Access
         On Node1, configure repository access using the repositories located at:

         1. https://repo.example.com/rhel9_10/BaseOS

         2. https://repo.example.com/rhel9_10/AppStream

         Ensure the repositories are enabled, persist across reboots, and can be
         used to install packages.

         LAB NOTE: The nodes already trust the HTTPS certificate for
         repo.example.com.

 3. (14) Configuring and Securing an Apache HTTP Service
         On Node1, configure the Apache HTTP Server to meet the following
         requirements:

         - The Apache web service must be installed, enabled, and running.

         - The web server must listen on TCP port 85.

         - The service must be accessible from both the local system and external
           hosts.

         - When curled or accessed via a web browser, the server must display the
           following message:

         1. Welcome to the Apache Web Server!

 4. (16) User and Group Management
         On Node1, perform the following user and group management tasks:

         1. Create a group named admins with a fixed GID of 3500.

         2. Create a group named users

         3. Create the following user accounts with the specified requirements:

           - harry

             - Primary group: admins

             - Secondary group users

             - User ID 3455

           - natasha

             - Supplementary groups: admins and users

             - User ID of 3456

           - sarah

             - Must not be a member of the admins group

             - Must not have access to an interactive shell

           - bruce

             - Member of  admins group

             - Home directory must be created explicitly

         4. Set the password for all created users to:

         5. password

 5. (12) Shared Group Directories and Permissions
         On Node1, as root, create shared collaboration directories for group-based
         access with the following requirements:

         1. Create the following directories:

           - /groups/admins

           - /groups/users

         2. Configure /groups/admins as follows:

           - The group owner of the directory must be admins

           - Members of the admins group must have full access (read, write, and
             execute)

           - No access must be granted to users outside the admin group

           - The directory owner must remain root, with full access

           - All newly created files and directories within /groups/admins must
             automatically inherit the admin group ownership

         3. Configure /groups/users as follows:

           - The group owner must be users

           - Owner and members of the users group must have read, write, and execute
             access

           - Other users must have no access

           - New files created in this directory can only be deleted by the file
             owner or root.

 6. (16) Configuring NFS + Autofs
         On Node1, configure autofs to automatically mount remote user home
         directories with the following requirements:

         - Install and enable the autofs service.

         - Configure automounting so that user home directories are accessed under
           /homes/remote.

         - The remote NFS export is available from server.example.com at
           /exports/home. This directory contains users john and mary home
           directories as /exports/home/john & /exports/home/mary.

         - Home directories must be mounted on demand and unmounted automatically
           after 60s of inactivity.

         - The autofs configuration must persist across reboots.

         - Do not manually mount the filesystem.

         LAB NOTE: server.example.com is provided by the lab.

 7. (8) Cron Job for User
         On Node1, as the user bruce, perform the following tasks:

         1. Create a cron job that executes daily at 12:45 AM.

         2. The job should print (echo) the message:

           1. EX200 Practice Test!

         3. The job should continue to exist and run as expected across reboots.

         Hint: Use the standard crontab for the user rather than placing scripts in
         /etc/cron.d unless explicitly instructed.

 8. (12) Ownership, Permissions, and ACLs
         On Node1, copy the file /etc/fstab to /var/tmp and configure its ownership
         and permissions to meet the following requirements:

         - The copied file must be owned by root.

         - The file must belong to the admins group.

         - The file must not be executable by any user.

         - The user owner and group owner should have read and write access.

         - User harry must have read and write access to the file.

         - User bruce can read but not write to the file.

         - User natasha must have no read or write access to the file.

         - All other users, including users created in the future, must have
           read-only access to the file.

         Note: Although ACLs are no longer listed as an exam objective for RHEL 10,
         they remain a simple yet powerful feature that every Linux system
         administrator should understand. They take only a few minutes to learn and
         are extremely useful for managing permissions in real-world environments,
         so it's well worth taking the time to become familiar with them.

 9. (8) Configure NTP Client Synchronization
         On Node1, configure the system to synchronize its system time with the NTP
         server time.google.com and meet the following requirements:

         - Configure Node1 to use time.google.com as its only time source.

         - Ensure time synchronization is enabled and active.

         - The configuration must persist across reboots.

         - Verify that the system clock is synchronized with the configured NTP
           server.

10. (10) Locate, Copy, and Secure Files
         On Node1, perform the following tasks:

         - Locate all regular files under the /etc directory that are larger than
           900 KB but smaller than 5 MB.

         - Copy all matching files to the directory /find/largefiles.

         - Preserve the original file ownership, permissions, and timestamps during
           the copy operation.

11. (8) Boot Configuration and Troubleshooting
         On Node1, ensure that system boot messages are displayed during startup to
         assist with troubleshooting.

         - Remove any kernel parameters that suppress boot messages so that verbose
           output is enabled.

         - The configuration must persist across reboots.

12. (8) Archive and Compress System Files
         On Node1, create a compressed archive of the directory /var/tmp with the
         following requirements:

         - The archive must include all files and subdirectories under /var/tmp

         - The archive must be compressed using gzip

         - Save the resulting archive as /root/backup.tar.gz

         - The operation should preserve file permissions and directory structure

13. (8) Configure Default File and Directory Permissions
         On Node1, configure the system so that for the user bruce, the following
         default permissions apply:

         - Newly created regular files must have permissions set to -r------- by
           default.

         - Newly created directories must have permissions set to dr-x------ by
           default.

         The configuration must apply automatically to all future files and
         directories created by bruce.

         Hint: think of umask

14. (8) Enforce Password Policies for New Users
         On Node1, configure the system so that all newly created users meet the
         following password requirements:

         - Passwords must expire after 30 days.

         - Passwords must be at least 9 characters long.

15. (10) Configure Sudo Access
         On Node1, perform the following tasks:

         - Create a new user jane and ensure that jane can execute commands with
           sudo.

         - Configure the system so that all members of the group admins can execute
           commands with sudo without being prompted for a password.

16. (12) Create a User Script That Executes at Login
         On Node1, perform the following tasks as the user jane:

         1. Create a shell script search_bash.sh that searches for the string "bash"
            in /etc/passwd and copies the matching lines, in the same order, to the
            file bash-users.txt in janes home directory.

         2. Configure the script to automatically run whenever jane logs in.

         Requirement:

         - Grant privileged access of /etc/passwd to user jane if necessary.

         - The script must be user-specific; do not modify system-wide login
           scripts.

================================ NODE2 ================================

17. (20) Reset Root Password
         On Node2, assume the root password is unknown. Reset the root password to:

         rootpass for root login.

18. (16) Logical Volume Configuration
         On Node2, create a logical volume named lvdata and configure it according
         to the following requirements:

         - The logical volume must be created from a volume group named vgstore and
           must use exactly 50 physical extents.

         - The volume group vgstore must be created from an lvm partition on vdb (or
           sdb, nvme0n2, or any available secondary disk as appropriate) and must
           use a physical extent size of 8 MiB.

         - Format the logical volume with the ext4 filesystem and mount it
           persistently on /mnt/data.

         LAB NOTE: For Questions 18–20, use /dev/vdc as the available secondary
         disk. /dev/vdb is in use.

19. (12) Create Swap Partition
         On Node2, perform the following tasks:

         1. Create a 512 MB swap partition on the same disk used previously (vdb,
            sdb, or nvme0n2, as appropriate).

         2. Configure the system to use this partition as swap space.

         3. Ensure the swap is enabled immediately and mounted persistently so that
            it is active after a reboot.

20. (14) Resize Logical Volume
         On Node2, resize the previously created logical volume lvdata in the
         vgstore volume group to use a total of 85 physical extents.

         - Add a third partition of appropriate size to the secondary disk and use
           if for this purpose.

         - Ensure that the filesystem on the logical volume is adjusted
           appropriately so that the new space is available for use.

         Requirement:

         - Ensure the logical volume remains mounted at /mnt/data and is usable
           after resizing.

21. (8) Enable Recommended Tuning Profile
         On Node2, perform the following task:

         - Enable the recommended tuning profile to optimize the system performance
           according to Red Hat best practices.

         - Verify that the tuning profile has been successfully applied and is
           active.

22. (8) Containers/Flatpak Configuration
         RHCSA 9 ONLY - Run a Rootless Container as a Systemd Service

         On Node2, as the non-root user russ (password: russpass), create and manage
         a container with the following requirements:

         Pull the container image registry.redhat.io/ubi9/ubi from the Red Hat
         registry (Create a developers.redhat.com account using a browser, if
         required, and authenticate to the registry using valid credentials).

         Run an interactive container named ubicon based on this image.

         Configure the container to:

         - Map host port 8089 to container port 8089

         - Persist data by binding two host directories, including /opt/out on the
           host to /opt/in inside the container, and a second host directory
           /opt/send to /opt/receive in the container.

         Finally, configure the container to be managed as a user-level systemd
         service with the name container-ubicon, ensuring it is enabled and
         automatically starts on system reboot without requiring root privileges.

         RHCSA 10 ONLY - Configure Flatpak Repositories

         On Node2, perform the following tasks:

         1. Install the flatpak package manager using the appropriate system package
            management tools.

         2. Add the official flathub remote repository to the system using the link:

           https://flathub.org/repo/flathub.flatpakrepo

         3. Add the official rhel flatpak remote repository if not present. Use the
            link:

           https://flatpaks.redhat.io/rhel.flatpakrepo

         4. Verify that all configured flatpak remotes are properly added to the
            system.

         BONUS Exam-Relevant Question: What if the flatpak question asked you to
         configure the above remotes for a specific user, nathan, at the user level
         only, rather than system-wide?

         LAB NOTE: Only the RHCSA 10 system-wide Flatpak section is graded. The
         RHCSA 9 container section and the nathan bonus are ungraded.

23. (10) Configure SELinux Booleans/System Journals
         On Node2, perform the following tasks:

         - Enable the SELinux boolean httpd_can_network_connect so that the Apache
           web server is allowed to initiate outbound network connections. Ensure
           the change persists across reboots.

         - Configure the system to preserve system journals.

24. (12) Secure File Transfer  / Key-Based Authentication
         On Node2, perform the following tasks as root:

         1. Configure key-based, passwordless SSH authentication from Node2 to Node1
            for secure access to the user natasha on Node1.

         2. Once authentication is established, securely copy the file /etc/fstab
            from Node2 to natasha’s home directory on Node1.

         3. Ensure that the copied file is owned by natasha and retains appropriate
            permissions for her to read and write.

         Requirement: Use a secure, encrypted method for the file transfer.

25. (18) At Job & Systemd Timer
         BOTH RHCSA 9 & 10 - Create a one-time at job

         On Node2, as the user russ, schedule a one-time job to run tonight at 21:30
         that appends the line:

         1. EX200 Mock Practice 1 Complete!

         to the file /home/russ/practice.log

         RHCSA 10 ONLY - Systemd Service & Timer

         On Node2, configure a recurring task by completing the following:

         - Create an executable script named log.sh in /usr/local/bin/ that writes
           the message RHCSA Practice Exam 1 Complete! to the system journal using
           the logger command.

         - Create a systemd oneshot service named log.service that runs the script.

         - Create a systemd timer named log.timer that triggers the service every 1
           minute and ensures missed runs are executed after reboot (persistent
           behavior).

         - Enable and start the timer so it begins working immediately and persists
           across reboots.

         - Verify that the timer is active and that the message appears repeatedly
           in the system journal as the timer executes.

         - Once you have confirmed the timer is working correctly, modify it so the
           service runs hourly instead.

                                   END
