# Trabajo 3 · Guía R10 (panel web)

Lo hace Warner. Aplicación propia en PHP sobre Apache, en `https://app01.mora.arali.test`.

| Archivo | Dónde | Para qué |
|---|---|---|
| `dir01/panel_directorio.sh` | dir01 | Cuenta de servicio `svc-panel`, su privilegio y rol, y el servicio `HTTP/app01` para el certificado |
| `app01/panel.sh` | app01 | Instala Apache y PHP, pide el certificado a la CA de FreeIPA y publica la app |
| `app01/panel-arali.conf` | app01 | Sitio HTTPS (solo TLS 1.2 y 1.3) |
| `app01/panel/*.php`, `estilo.css` | app01 | La aplicación |

## Cómo funciona

| Qué pide R10 | Cómo lo hace el panel |
|---|---|
| Cualquier persona entra con su cuenta | `index.php` manda usuario y clave a `/ipa/session/login_password` de dir01: valida el KDC, así que cuentan el bloqueo por intentos y las cuentas deshabilitadas |
| Cambia su contraseña | `clave.php` usa `/ipa/session/change_password`: FreeIPA aplica la política de R4 (12 o 16 caracteres, historial, etc.). Si la clave venció, el login lleva directo aquí |
| TI ve usuarios con su estado | `user_find` con la cuenta de servicio: usuario, nombre, departamento y Activo/Deshabilitado |
| Crea, asigna a grupo, bloquea y desbloquea | `user_add` (con clave temporal que vence al primer ingreso), `group_add_member`/`group_remove_member`, `user_disable`/`user_enable` y `user_unlock` |
| Cuenta de servicio limitada | `svc-panel` no es admin ni está en ningún grupo (no entra a ningún equipo). Tiene un rol con un privilegio de solo esos permisos. Su clave está en `/etc/panel-arali/svc.ini` (640, root:www-data), fuera del repositorio |
| Registra cada acción con la persona | `/var/log/panel-arali/acciones.log`: fecha, persona, IP, acción, sobre quién y resultado |

**Dos capas de control**: FreeIPA decide qué puede hacer `svc-panel` (el rol), y el panel decide quién puede pedirle algo (solo el grupo `ti`, revisado en el directorio en cada página). El panel nunca toca `admin` ni `svc-panel`, y nadie puede deshabilitarse a sí mismo.

---

## 0. Preparar
1. Instantánea de las 3 VM: `antes-r10`.
2. Copiar (PowerShell, carpeta del repo):
   ```powershell
   scp -P 2210 dir01/panel_directorio.sh localadmin@127.0.0.1:~/trabajo3/dir01/
   scp -P 2220 -r app01 localadmin@127.0.0.1:~/trabajo3/
   ```

## 1. Directorio (dir01)
```bash
cd ~/trabajo3/dir01 && chmod +x panel_directorio.sh && kinit admin && ./panel_directorio.sh
```
Pide una clave para `svc-panel` (solo letras y números, 12 o más). Anótenla fuera del repo: se vuelve a pedir en app01.
📸 **30_R10_cuenta_servicio**

**Probar que la cuenta es limitada** (en dir01):
```bash
kdestroy; kinit svc-panel
ipa user-find --sizelimit=3 | grep "User login"           # puede leer usuarios
ipa group-add-member admins --users=jose.alvarado          # debe fallar: no puede hacer admin a nadie
ipa pwpolicy-mod --minlength=4                              # debe fallar: no toca políticas
ipa hbacrule-enable allow_all                               # debe fallar: no toca el acceso
kdestroy; kinit admin
```
📸 **31_R10_svc_limitada**

## 2. Panel (app01)
```bash
cd ~/trabajo3/app01 && chmod +x panel.sh && sudo ./panel.sh
```
Pide la clave de `svc-panel`. Debe terminar con el certificado en `MONITORING`, `Syntax OK` y Apache escuchando en 443.
📸 **32_R10_panel_instalado**

**En Windows**, para que el navegador confíe en el certificado (además es evidencia de R2):
```powershell
scp -P 2210 localadmin@127.0.0.1:/etc/ipa/ca.crt $HOME\Downloads\ca-mora.crt
```
Doble clic en `ca-mora.crt` → Instalar certificado → Usuario actual → "Colocar todos los certificados en el siguiente almacén" → **Entidades de certificación raíz de confianza** → Finalizar. Cierren y abran el navegador.

Abrir `https://app01.mora.arali.test` (el archivo hosts de Windows ya apunta a 192.168.56.20). Debe abrir **sin advertencia** y con candado.

## 3. Pruebas (capturas con el reloj de Windows visible)
1. **Persona sin TI**: entrar como `jose.alvarado`. Ve su nombre y grupos, y no ve la sección de usuarios. 📸 **33a_R10_usuario_normal**
2. **Cambio de clave**: como jose, cambiar la contraseña:
   - con una nueva débil (`Ventas2026`) → "El directorio rechazó la nueva contraseña";
   - con una válida → "Contraseña cambiada". Anótenla.
   📸 **33b_R10_cambio_clave**
3. **TI**: salir y entrar como `diego.araya`. Ve la tabla con los 20 usuarios y su estado. 📸 **34a_R10_ti_lista**
4. **Crear**: `prueba.panel`, Prueba, Panel, ventas → muestra la clave temporal. 📸 **34b_R10_ti_crear**
5. **Bloquear y desbloquear** a `prueba.panel` (Bloquear → Deshabilitado → Desbloquear). 📸 **34c_R10_ti_bloquear**
6. **Registro** (app01):
   ```bash
   sudo column -t -s $'\t' /var/log/panel-arali/acciones.log | tail -n 15
   ```
   📸 **35_R10_registro_acciones**

Las **pruebas 9 y 10** (cambio de departamento y baja) también se pueden hacer desde el panel, con los botones Asignar y Bloquear. Las hacemos juntas en su propio paso.

## Si algo falla
- **"La cuenta de servicio no pudo iniciar sesión"**: la clave de `/etc/panel-arali/svc.ini` no coincide, o `svc-panel` quedó bloqueada por intentos (`ipa user-status svc-panel` y `ipa user-unlock svc-panel`).
- **La lista dice "Activo" para alguien deshabilitado**: el rol no tiene el permiso de lectura de `nsaccountlock`. En dir01: `ipa permission-find --attrs=nsaccountlock` y agregar el que falte con `ipa privilege-add-permission "Panel Arali" --permissions="..."`.
- **"Insufficient access"** en una acción: falta un permiso en el privilegio. Mismo comando, con el permiso que nombre el error.
- **Errores de PHP**: `sudo tail -n 20 /var/log/apache2/panel-error.log`.

## Para la defensa
- **Por qué no se usa admin**: si alguien compromete app01 y lee `svc.ini`, solo obtiene lo que el rol permite, no el directorio entero.
- **Por qué el login va contra el KDC**: así el panel respeta el bloqueo de R4 y las bajas de la prueba 10 sin código extra.
- **La clave temporal no se registra**: la bitácora guarda la acción y la persona, nunca contraseñas.
- **CSRF y cookies**: cada formulario lleva un token, y la cookie de sesión es `Secure`, `HttpOnly` y `SameSite=Strict`.
