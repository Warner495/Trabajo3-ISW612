#!/bin/bash
# Trabajo 3 ISW-612 · Prueba 7 desde pc01: navegación por el proxy de app01
# Uso (en pc01): ./probar_proxy.sh     curl pide la clave de cada persona (no queda en el historial)
PROXY=http://app01.mora.arali.test:3128
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

p(){ # p "descripción" usuario|- url
  local cred=(); [[ $2 != - ]] && cred=(--proxy-user "$2")
  [[ $2 != - ]] && echo "   (clave de $2)"
  r=$(curl -s -o /dev/null -w '%{http_connect} %{http_code}' --max-time 15 -x "$PROXY" "${cred[@]}" "$3")
  printf '%-42s ' "$1"
  case $r in
    407*) echo "DENEGADA (el proxy pide usuario y clave)";;
    403*) echo "BLOQUEADA (403 del proxy)";;
    200\ 0*) echo "SIN RESPUESTA DEL SITIO";;
    200*) echo "PERMITIDA (web ${r#* })";;
    *) echo "otro resultado: $r";;
  esac
}

echo "==== $(hostname -f) · $(date) · Prueba 7"
p "1. Sin credenciales"                 -              https://www.google.com
p "2. Ventas a una red social"          jose.alvarado  https://www.facebook.com
p "   Ventas a un sitio permitido"      jose.alvarado  https://www.google.com
p "   Finanzas a una red social"        carlos.solis   https://www.youtube.com
p "3. TI a una red social"              diego.araya    https://www.facebook.com
p "   Externos a cualquier sitio"       pablo.jimenez  https://www.google.com
printf '%-42s ' "4. Sin pasar por el proxy"
curl -s -o /dev/null --max-time 8 --noproxy '*' https://www.google.com && echo "CONECTÓ (mal)" || echo "SIN CONEXIÓN"
printf '%-42s ' "   Sin proxy y por IP (1.1.1.1)"
curl -s -o /dev/null --max-time 8 --noproxy '*' https://1.1.1.1 && echo "CONECTÓ (mal)" || echo "SIN CONEXIÓN"
echo
echo "Ventas solo navega L-V 7:00-18:00: fuera de ese horario el punto 2 se bloquea por horario."
