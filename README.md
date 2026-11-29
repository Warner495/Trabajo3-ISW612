# Trabajo 3 ISW-612 · Directorio centralizado para Aralí Logística

UTN San Carlos · Prof. Marcos Castro · Warner Mora y Deiner Brenes
**Ruta B: FreeIPA** · dominio `mora.arali.test` · reino `MORA.ARALI.TEST`

## Arquitectura

![Diagrama](docs/diagrama.png)

| VM | Sistema | Red interna | Solo anfitrión | Función |
|---|---|---|---|---|
| dir01.mora.arali.test | Rocky Linux 9 (4 GB, 2 CPU) | 192.168.50.10 | 192.168.56.10 | Servidor FreeIPA |
| app01.mora.arali.test | Ubuntu Server 24.04 (4 GB, 1 CPU) | 192.168.50.20 | 192.168.56.20 | Proxy, SFTP, panel web. Cliente IPA |
| pc01.mora.arali.test | Ubuntu Server 24.04 (2 GB, 1 CPU) | 192.168.50.30 | — | Estación de trabajo. Cliente IPA |

## Estructura

```
dir01/instalar_dir01.sh     Instalación de FreeIPA (red, nombres, firewall, servidor, NTP)
clientes/unir_cliente.sh    Une app01 o pc01 al dominio (red, nombres, ipa-client-install)
carga/usuarios.csv          20 usuarios: 8 del Taller 8, la pareja y 10 más
carga/carga_masiva.sh       R1: crea grupos y usuarios en FreeIPA desde el CSV
docs/diagrama.svg|png       Diagrama de arquitectura
docs/GUIA_AVANCE.md         Paso a paso de la revisión de avance
docs/bitacora_ia.md         Bitácora de uso de IA
capturas/                   Archivos .pcap de la prueba 2
```

## Reproducir la instalación

1. Crear las 3 VM según la tabla de `docs/GUIA_AVANCE.md` (sección 0).
2. dir01: `sudo ./dir01/instalar_dir01.sh`
3. dir01: `kinit admin && cd carga && ./carga_masiva.sh usuarios.csv`
4. app01: `sudo ./clientes/unir_cliente.sh app01`
5. pc01: `sudo ./clientes/unir_cliente.sh pc01` y luego deshabilitar su adaptador NAT.

Ningún script guarda contraseñas: todas se piden al ejecutar.

## Grupos

| Grupo | Uso |
|---|---|
| ventas, finanzas, ti, externos | Departamentos (R1, R5, R7, R8) |
| ti-admin | Rol administrador: sudo completo en los tres equipos (R6) |
| ti-soporte | Rol soporte: reiniciar servicios y ver registros en app01 y pc01 (R6) |
