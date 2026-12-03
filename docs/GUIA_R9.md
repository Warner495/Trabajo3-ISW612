# Trabajo 3 · Guía R9 (firewall)

Escrito por Deiner (con ayuda de Claude) · lo ejecuta Warner en las VM. La justificación de cada puerto está en `docs/puertos.md`.

## 0. Preparar
1. Instantánea de las 3 VM: `antes-r9`.
2. `git pull` y copiar (PowerShell, carpeta del repo):
   ```powershell
   scp -P 2210 dir01/firewall.sh localadmin@127.0.0.1:~/trabajo3/dir01/
   scp -P 2220 app01/firewall.sh localadmin@127.0.0.1:~/trabajo3/app01/
   scp -J localadmin@127.0.0.1:2220 pc01/firewall.sh pc01/probar_red.sh localadmin@192.168.50.30:~/trabajo3/pc01/
   ```

## 1. Aplicar (en este orden, cada uno en su VM)
```bash
cd ~/trabajo3/dir01 && chmod +x firewall.sh && sudo ./firewall.sh     # dir01
cd ~/trabajo3/app01 && chmod +x firewall.sh && sudo ./firewall.sh     # app01
cd ~/trabajo3/pc01  && chmod +x *.sh && sudo ./firewall.sh            # pc01
```
La sesión SSH no se corta: las reglas permiten el SSH por el que están conectados antes de activarse.
📸 **25_R9_firewall_dir01**, **26_R9_firewall_app01**, **27_R9_firewall_pc01**

## 2. Probar
En pc01:
```bash
./probar_red.sh
```
📸 **28_R9_pc01_puertos**

En Windows (PowerShell):
```powershell
Test-NetConnection 192.168.56.10 -Port 389
Test-NetConnection 192.168.56.10 -Port 443
Test-NetConnection 192.168.56.20 -Port 3128
```
Esperado: False, True, False.
📸 **29_R9_desde_windows**

## 3. Que nada se haya roto
En pc01, repetir rápido:
```bash
./probar_proxy.sh          # mismos resultados de la prueba 7
ssh diego.araya@app01.mora.arali.test hostname     # SSH a app01 sigue funcionando
```
Si algo dejó de funcionar, el firewall bloqueó un puerto que sí hacía falta: revisen `sudo ufw status numbered` o `sudo firewall-cmd --list-all-zones` y anoten el caso en problemas encontrados.

## Para la defensa
- **Entrada denegada por defecto**: `ufw default deny incoming` y, en firewalld, cada zona rechaza lo que no esté en su lista.
- **"Solo la red interna"** se cumple dos veces: el servicio escucha en la IP interna (Squid, sshd-sftp) y el firewall solo acepta ese origen.
- **pc01 sin salida directa**: no tiene NAT (no hay ruta) y además su firewall niega toda salida que no sea a dir01 o app01. Son dos capas.
- **¿Por qué SSH en la zona NAT de dir01?** Es la entrada de administración por el reenvío de VirtualBox. Ningún puerto del directorio está en esa zona.
