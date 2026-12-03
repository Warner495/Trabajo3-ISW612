#!/bin/bash
# Trabajo 3 ISW-612 · R7 · Lo que R7 necesita en el directorio
# Uso (en dir01):  kinit admin  &&  ./r7_r8_directorio.sh
set -uo pipefail
export LC_ALL=C
klist -s || { echo "Sin tique de Kerberos: ejecute 'kinit admin'"; exit 1; }
D=mora.arali.test
run(){ local out
  if out=$("$@" 2>&1); then echo "  ok        $*"
  elif grep -qiE "already|no modifications" <<<"$out"; then echo "  ya estaba $*"
  else echo "  ERROR     $*"; echo "$out" | sed 's/^/            /'; fi; }

echo "==> Grupo empleados (carpeta publico del Taller 8): todos menos externos"
run ipa group-add empleados --desc="Ventas, Finanzas y TI"
run ipa group-add-member empleados --groups=ventas --groups=finanzas --groups=ti

echo "==> Servicio sshd-sftp: SFTP a las carpetas sin abrir sesión en app01"
# El login (sshd) sigue negado a ventas y externos en app01; el SFTP es otro servicio HBAC
run ipa hbacsvc-add sshd-sftp --desc="SFTP de /srv/arali en app01 (puerto 2222)"
run ipa hbacrule-add carpetas_sftp --desc="Todos los departamentos usan sus carpetas por SFTP"
run ipa hbacrule-add-user carpetas_sftp --groups=ventas --groups=finanzas --groups=ti --groups=externos
run ipa hbacrule-add-host carpetas_sftp --hostgroups=srv-aplicaciones
run ipa hbacrule-add-service carpetas_sftp --hbacsvcs=sshd-sftp

echo "==> Comprobación en app01: sshd (sesión) vs sshd-sftp (archivos)"
for u in sofia.vargas pablo.jimenez carlos.solis; do
  for s in sshd sshd-sftp; do
    r=$(ipa hbactest --user=$u --host=app01.$D --service=$s | grep -o "Access granted: [A-Za-z]*")
    printf '  %-15s %-10s %s\n' "$u" "$s" "$r"
  done
done
