# Problemas encontrados (para el informe)

| # | Fecha | Problema | Causa | Solución |
|---|---|---|---|---|
| 1 | 28/11/2026 | La verificación con `ipa user-find \| grep "User login"` devolvía 0 aunque los 20 usuarios existían | Rocky quedó en español y `ipa` imprime las etiquetas traducidas | Forzar `export LC_ALL=C` antes de los comandos de verificación |
| 2 | 28/11/2026 | app01 se quedaba colgado en el arranque en "Begin: Loading essential drivers" tras reiniciar la laptop | VM con 2 CPU sobre un i9-14900HX (núcleos híbridos P/E) en VirtualBox | Dejar app01 con 1 CPU; arrancó normal |
| 3 | 28/11/2026 | app01 y pc01 mostraban la hora en UTC (6 h adelante) en el prompt | Ubuntu Server instala con zona UTC por defecto | `timedatectl set-timezone America/Costa_Rica` (agregado a `unir_cliente.sh`) |
| 4 | 28/11/2026 | sofia.vargas no podía entrar a pc01: "Password" rechazado 2 veces | La clave temporal escrita no coincidía con la usada en la carga masiva | `ipa user-status` mostró los intentos fallidos en dir01 (la red y Kerberos funcionaban); se asignó una temporal nueva con `ipa passwd` |
| 5 | 28/11/2026 | `ssh` a pc01 rechazaba la clave de localadmin | Se intentó conectar mientras pc01 todavía estaba en el instalador (respondía el SSH del instalador) | Esperar a que termine la instalación y reiniciar; borrar la huella vieja con `ssh-keygen -R` |
| 6 | 28/11/2026 | El salto `ssh -J` a pc01 daba "Connection refused" | app01 estaba apagada (es el único camino a pc01 sin NAT) | Encender primero dir01, luego app01 y pc01 |
