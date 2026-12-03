#!/bin/bash
# Trabajo 3 ISW-612 · R8 · Reporte de uso del proxy por usuario
# Uso: sudo reporte_proxy.sh [usuario] [archivo_log]      (TOP=5 para cambiar el top 10)
# Formato del log de Squid: hora duración ip CÓDIGO/estado bytes método URL USUARIO ...
QUIEN=${1:-}
LOG=${2:-/var/log/squid/access.log}
TOP=${TOP:-10}
[[ -r $LOG ]] || { echo "No se puede leer $LOG (use sudo)"; exit 1; }

# Una línea por petición: usuario OK|NO dominio  (NO = TCP_DENIED)
datos=$(awk -v q="$QUIEN" '
  { u=$8; split($4,c,"/"); h=$7
    sub(/^[a-zA-Z]+:\/\//,"",h); sub(/\/.*/,"",h); sub(/:[0-9]+$/,"",h); h=tolower(h)
    if (u=="-") { if (c[2]=="407") anonimas++; next }        # sin credenciales: no hay persona
    if (q!="" && u!=q) next
    print u, (c[1] ~ /DENIED/ ? "NO" : "OK"), h }
  END { print "-", "SIN", anonimas+0 }' "$LOG")

desde=$(date -d "@$(head -1 "$LOG" | cut -d' ' -f1)" '+%F %R' 2>/dev/null)
hasta=$(date -d "@$(tail -1 "$LOG" | cut -d' ' -f1)" '+%F %R' 2>/dev/null)
echo "Reporte de uso del proxy · $(hostname -f) · $(date '+%F %R')"
echo "Registro: $LOG  ($desde a $hasta)"

for u in $(awk '$1!="-"{print $1}' <<<"$datos" | sort -u); do
  ok=$(awk -v u="$u" '$1==u && $2=="OK"' <<<"$datos" | wc -l)
  no=$(awk -v u="$u" '$1==u && $2=="NO"' <<<"$datos" | wc -l)
  echo
  echo "=== $u   (permitidas: $ok, denegadas: $no)"
  echo "  Sitios más visitados:"
  awk -v u="$u" '$1==u && $2=="OK"{print $3}' <<<"$datos" | sort | uniq -c | sort -rn | head -n "$TOP" | sed 's/^/   /'
  echo "  Accesos denegados:"
  den=$(awk -v u="$u" '$1==u && $2=="NO"{print $3}' <<<"$datos" | sort | uniq -c | sort -rn | sed 's/^/   /')
  echo "${den:-     (ninguno)}"
done
if [[ -z $QUIEN ]]; then
  echo; echo "Peticiones sin credenciales (407): $(awk '$2=="SIN"{print $3}' <<<"$datos")"
fi
