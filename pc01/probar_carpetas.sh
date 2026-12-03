#!/bin/bash
# Trabajo 3 ISW-612 · Prueba de R7 desde pc01 por SFTP (mismas pruebas de P-05 del Taller 8)
# Uso (en pc01, como localadmin): ./probar_carpetas.sh
# Pide la clave de cada persona una vez (kinit); después SFTP entra con el tique de Kerberos.
APP=app01.mora.arali.test
USUARIOS="jose.alvarado sofia.vargas carlos.solis maria.castillo fernando.ulate pablo.jimenez"

for u in $USUARIOS; do
  KRB5CCNAME=FILE:/tmp/kc_$u klist -s 2>/dev/null && continue
  echo "Clave de $u:"; KRB5CCNAME=FILE:/tmp/kc_$u kinit "$u" || exit 1
done

t(){ # t usuario "comando sftp" ...  -> PERMITIDO o DENEGADO
  local u=$1; shift
  echo "escrito por $u $(date '+%F %T')" > /tmp/arch_$u.txt
  printf '%s\n' "$@" > /tmp/lote_$u
  printf '[%-15s] %-58s ' "$u" "$*"
  if KRB5CCNAME=FILE:/tmp/kc_$u sftp -q -P 2222 -b /tmp/lote_$u \
       -o PreferredAuthentications=gssapi-with-mic -o StrictHostKeyChecking=accept-new "$u@$APP" >/tmp/sal_$u 2>&1
  then echo "PERMITIDO"; else echo "DENEGADO"; fi
}

echo; echo "==== $(hostname -f) · $(date) · CUMPLIMIENTO (todo debe decir PERMITIDO)"
t jose.alvarado   "put /tmp/arch_jose.alvarado.txt ventas/informe.txt"
t sofia.vargas    "put /tmp/arch_sofia.vargas.txt ventas/informe.txt"      # edita el archivo de jose
t carlos.solis    "put /tmp/arch_carlos.solis.txt finanzas/balance.txt"
t fernando.ulate  "put /tmp/arch_fernando.ulate.txt ti/equipos.txt"
t maria.castillo  "get ventas/informe.txt /tmp/leido_maria.txt"
t pablo.jimenez   "get finanzas/balance.txt /tmp/leido_pablo.txt"
t carlos.solis    "put /tmp/arch_carlos.solis.txt publico/aviso.txt"
t jose.alvarado   "get publico/aviso.txt /tmp/leido_jose.txt"

echo; echo "==== RECHAZO (todo debe decir DENEGADO)"
t jose.alvarado   "ls finanzas"
t carlos.solis    "ls ventas"
t fernando.ulate  "get finanzas/balance.txt /tmp/x"
t maria.castillo  "put /tmp/arch_maria.castillo.txt ventas/informe.txt"
t maria.castillo  "rm ventas/informe.txt"
t pablo.jimenez   "put /tmp/arch_pablo.jimenez.txt finanzas/balance.txt"
t pablo.jimenez   "ls ventas"
t pablo.jimenez   "ls publico"
t jose.alvarado   "rm publico/aviso.txt"

echo; echo "==== Ventas sigue sin poder abrir una sesión en app01 (puerto 22):"
KRB5CCNAME=FILE:/tmp/kc_jose.alvarado ssh -o PreferredAuthentications=gssapi-with-mic -o BatchMode=yes \
  jose.alvarado@$APP true 2>&1 | tail -1
