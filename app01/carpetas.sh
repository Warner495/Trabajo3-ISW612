#!/bin/bash
# Trabajo 3 ISW-612 · R7 · Carpetas de /srv/arali (P-05 del Taller 8) con grupos del directorio
# y SFTP en el puerto 2222 (servicio sshd-sftp). Uso (en app01): sudo ./carpetas.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecutar con sudo"; exit 1; }
AQUI=$(dirname "$(readlink -f "$0")")
R=/srv/arali

echo "==> Paquetes: acl (setfacl) y sssd-tools (sss_cache)"
apt-get install -y acl sssd-tools >/dev/null

echo "==> Los grupos se resuelven desde el directorio (SSSD)"
sss_cache -E
for g in ventas finanzas ti externos empleados; do getent group "$g" >/dev/null || { echo "Falta el grupo $g en el directorio"; exit 1; }; done

echo "==> Carpetas: setgid (2) para que todo herede el grupo del departamento"
install -d -m 0755 -o root -g root $R
for g in ventas finanzas ti; do
  install -d -m 2770 -o root -g "$g" "$R/$g"
  setfacl -m g::rwx,d:g::rwx,d:o::--- "$R/$g"            # los compañeros editan los archivos de otros
done
install -d -m 3770 -o root -g empleados $R/publico       # sticky (1): nadie borra lo ajeno
setfacl -m d:g::r-x,d:o::--- $R/publico                  # todos leen, cada uno escribe lo suyo

echo "==> Excepciones del Taller 8"
setfacl -m u:maria.castillo:r-x,d:u:maria.castillo:r-x $R/ventas      # jefa de Finanzas lee Ventas
setfacl -m u:pablo.jimenez:r-x,d:u:pablo.jimenez:r-x $R/finanzas      # auditor solo lee Finanzas

echo "==> Servicio sshd-sftp en 192.168.50.20:2222 (solo SFTP, sin terminal)"
# OpenSSH usa el nombre del programa como servicio PAM: sshd-sftp -> /etc/pam.d/sshd-sftp -> regla HBAC propia
ln -sf /usr/sbin/sshd /usr/sbin/sshd-sftp
cp /etc/pam.d/sshd /etc/pam.d/sshd-sftp
install -m 0644 "$AQUI/sshd_sftp_config" /etc/ssh/sshd_sftp_config
install -m 0644 "$AQUI/sshd-sftp.service" /etc/systemd/system/sshd-sftp.service
/usr/sbin/sshd-sftp -t -f /etc/ssh/sshd_sftp_config
systemctl daemon-reload
systemctl enable --now sshd-sftp
systemctl restart sshd-sftp
sleep 1

echo "==> Resultado"
ls -ld $R $R/*
getfacl -p $R/ventas $R/finanzas 2>/dev/null | grep -E "^# file|user:|group:" 
ss -ltnp | grep -E ":2222 " || echo "sshd-sftp NO está escuchando"
