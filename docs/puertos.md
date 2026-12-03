# Tabla de puertos (R9)

Política: **entrada denegada por defecto** en las tres VM. Solo se abre lo que cada servicio necesita, y desde la red que lo necesita.
Redes: interna `192.168.50.0/24` (enp0s8), solo anfitrión `192.168.56.0/24` (enp0s9, administración desde Windows), NAT `10.0.2.0/24` (enp0s3, salida a internet y SSH reenviado por VirtualBox).

## dir01 (firewalld)

| Zona / interfaz | Puerto | Servicio | Por qué |
|---|---|---|---|
| internal / enp0s8 | 88 tcp/udp, 464 tcp/udp | Kerberos y cambio de clave | Inicio de sesión de los clientes y `passwd` |
| internal / enp0s8 | 389 tcp | LDAP | SSSD consulta usuarios y grupos con GSSAPI cifrado; Squid hace bind con StartTLS |
| internal / enp0s8 | 636 tcp | LDAPS | LDAP sobre TLS (panel web R10) |
| internal / enp0s8 | 80, 443 tcp | HTTP/HTTPS de IPA | API que usan `ipa` e `ipa-client-install`; el 80 solo publica la CA y redirige a HTTPS |
| internal / enp0s8 | 123 udp | NTP | pc01 no tiene internet y toma la hora de dir01 (Kerberos falla con más de 5 min de diferencia) |
| internal / enp0s8 | 22 tcp | SSH | TI entra a dir01 (HBAC lo limita a ti) |
| work / enp0s9 | 443 tcp | Consola web | Administración desde el navegador de Windows |
| work / enp0s9 | 22 tcp | SSH | Administración |
| public / enp0s3 | 22 tcp | SSH | Llega por el reenvío 2210 de VirtualBox. **Ningún puerto del directorio** se abre en esta zona |

## app01 (ufw)

| Interfaz | Origen | Puerto | Servicio | Por qué |
|---|---|---|---|---|
| enp0s3 | 10.0.2.0/24 | 22 | SSH | Administración por el reenvío 2220 |
| enp0s8 | 192.168.50.0/24 | 22 | SSH | TI y Finanzas (HBAC); SSO con Kerberos desde pc01 |
| enp0s8 | 192.168.50.0/24 | 2222 | SFTP (sshd-sftp) | Carpetas de /srv/arali (R7) |
| enp0s8 | 192.168.50.0/24 | 3128 | Squid | Proxy solo para la red interna (R8). Además Squid escucha solo en 192.168.50.20 |
| enp0s8 | 192.168.50.0/24 | 443 | Panel web | R10 desde pc01 |
| enp0s9 | 192.168.56.0/24 | 443 | Panel web | R10 desde el navegador de Windows |
| salida | — | todo | — | app01 es quien sale a internet en nombre del proxy |

## pc01 (ufw, entrada **y salida** denegadas por defecto)

| Dirección | Destino | Puerto | Para qué |
|---|---|---|---|
| entrada | desde 192.168.50.0/24 | 22 tcp | Administración (salto por app01) |
| salida | dir01 | 88, 464 | Kerberos |
| salida | dir01 | 389, 636 tcp | LDAP (SSSD) |
| salida | dir01 | 443 tcp | API de FreeIPA |
| salida | dir01 | 123 udp | Hora |
| salida | dir01 | 22 tcp | SSH de TI a dir01 |
| salida | app01 | 3128 tcp | **Única salida web: el proxy** |
| salida | app01 | 2222 tcp | SFTP de carpetas |
| salida | app01 | 22 tcp | SSH con Kerberos (SSO) |
| salida | app01 | 443 tcp | Panel web |

pc01 no tiene el adaptador NAT, así que no tiene ruta a internet. Además, el firewall niega toda salida que no sea hacia dir01 o app01: aunque alguien le conecte el NAT, solo puede navegar por el proxy.

## Cómo se prueba
- **Desde pc01**: `./probar_red.sh` (lo necesario ABIERTO, internet directo cerrado).
- **Desde Windows** (PowerShell), los puertos del directorio no se ven desde fuera de la red interna:
  ```powershell
  Test-NetConnection 192.168.56.10 -Port 389    # False: LDAP no está en la zona work
  Test-NetConnection 192.168.56.10 -Port 443    # True: consola web
  Test-NetConnection 192.168.56.20 -Port 3128   # False: el proxy solo atiende a la red interna
  ```
