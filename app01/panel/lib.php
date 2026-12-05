<?php
// Trabajo 3 ISW-612 · R10 · Funciones comunes del panel
declare(strict_types=1);
date_default_timezone_set('America/Costa_Rica');   // la bitácora con la hora local

const IPA = 'https://dir01.mora.arali.test';
const CA_IPA = '/etc/ipa/ca.crt';                       // CA propia de FreeIPA (R2)
const BITACORA = '/var/log/panel-arali/acciones.log';
const DEPARTAMENTOS = ['ventas', 'finanzas', 'ti', 'externos'];
const PROTEGIDAS = ['admin', 'svc-panel'];              // el panel nunca las toca

session_set_cookie_params(['secure' => true, 'httponly' => true, 'samesite' => 'Strict']);
session_start();

function cfg(): array
{
    static $c = null;
    return $c ??= parse_ini_file('/etc/panel-arali/svc.ini', false, INI_SCANNER_RAW);
}

// Petición HTTPS a FreeIPA: devuelve [código, cabeceras, cuerpo]
function http(string $ruta, array $opciones): array
{
    $cab = [];
    $ch = curl_init(IPA . $ruta);
    curl_setopt_array($ch, $opciones + [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CAINFO => CA_IPA,
        CURLOPT_TIMEOUT => 15,
        CURLOPT_HEADERFUNCTION => function ($ch, $linea) use (&$cab) {
            if (str_contains($linea, ':')) {
                [$k, $v] = explode(':', $linea, 2);
                $cab[strtolower(trim($k))] = trim($v);
            }
            return strlen($linea);
        },
    ]);
    $cuerpo = (string) curl_exec($ch);
    $codigo = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
    curl_close($ch);
    return [$codigo, $cab, $cuerpo];
}

function formulario(array $campos, ?string $jar = null): array
{
    $o = [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => http_build_query($campos),
        CURLOPT_HTTPHEADER => ['Referer: ' . IPA . '/ipa', 'Accept: text/plain'],
    ];
    if ($jar) {
        $o[CURLOPT_COOKIEJAR] = $jar;
        $o[CURLOPT_COOKIEFILE] = $jar;
    }
    return $o;
}

// Valida usuario y clave contra el KDC de dir01: 'ok', 'password-expired', 'invalid-password', 'denied'...
function ipa_login(string $u, string $p, ?string $jar = null): string
{
    [$c, $h] = http('/ipa/session/login_password', formulario(['user' => $u, 'password' => $p], $jar));
    return $c === 200 ? 'ok' : ($h['x-ipa-rejection-reason'] ?? "error $c");
}

// Cambio de clave hecho por la propia persona: FreeIPA aplica la política (R4)
function ipa_cambiar_clave(string $u, string $vieja, string $nueva): array
{
    [, $h] = http('/ipa/session/change_password',
        formulario(['user' => $u, 'old_password' => $vieja, 'new_password' => $nueva]));
    $r = $h['x-ipa-pwchange-result'] ?? 'error';
    return [$r === 'ok', $h['x-ipa-pwchange-policy-error'] ?? $r];
}

// Llamada a la API de FreeIPA con la cuenta de servicio (nunca con admin)
function svc(string $metodo, array $args = [], array $opciones = []): array
{
    static $jar = null;
    if ($jar === null) {
        $jar = tempnam(sys_get_temp_dir(), 'ipa');
        register_shutdown_function(fn() => @unlink($jar));
        if (ipa_login(cfg()['usuario'], cfg()['clave'], $jar) !== 'ok') {
            throw new RuntimeException('La cuenta de servicio no pudo iniciar sesión en FreeIPA');
        }
    }
    $json = json_encode(['method' => $metodo, 'params' => [$args, (object) $opciones], 'id' => 0]);
    [$c, , $cuerpo] = http('/ipa/session/json', [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => $json,
        CURLOPT_COOKIEFILE => $jar,
        CURLOPT_COOKIEJAR => $jar,
        CURLOPT_HTTPHEADER => ['Referer: ' . IPA . '/ipa', 'Content-Type: application/json', 'Accept: application/json'],
    ]);
    $r = json_decode($cuerpo, true);
    if (!is_array($r)) {
        throw new RuntimeException("Respuesta inválida de FreeIPA (HTTP $c)");
    }
    if (!empty($r['error'])) {
        throw new RuntimeException($r['error']['message'] ?? 'Error de FreeIPA');
    }
    return $r['result'];
}

// Bitácora: fecha, persona que lo hizo, IP, acción, sobre quién, resultado
function registrar(string $accion, string $sobre, string $resultado): void
{
    $limpio = fn(string $s) => str_replace(["\t", "\n", "\r"], ' ', $s);
    $linea = implode("\t", array_map($limpio, [
        date('c'), $_SESSION['usuario'] ?? '-', $_SERVER['REMOTE_ADDR'] ?? '-', $accion, $sobre, $resultado,
    ])) . "\n";
    file_put_contents(BITACORA, $linea, FILE_APPEND | LOCK_EX);
}

function e(?string $s): string
{
    return htmlspecialchars((string) $s, ENT_QUOTES);
}

function csrf(): string
{
    return $_SESSION['csrf'] ??= bin2hex(random_bytes(16));
}

function revisar_csrf(): void
{
    if (!hash_equals(csrf(), (string) ($_POST['csrf'] ?? ''))) {
        http_response_code(400);
        exit('Solicitud inválida');
    }
}

function usuario_valido(string $u): bool
{
    return (bool) preg_match('/^[a-z][a-z0-9._-]{1,62}$/', $u);
}

// Clave temporal que cumple las dos políticas (18 caracteres, mayúscula, minúscula y número)
function clave_temporal(): string
{
    return 'Ar' . bin2hex(random_bytes(7)) . 'X9';
}

function encabezado(string $titulo): void
{
    echo '<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">',
        '<title>', e($titulo), ' · Aralí Logística</title><link rel="stylesheet" href="estilo.css"></head><body>',
        '<header><strong>Aralí Logística</strong> · Panel de cuentas';
    if (!empty($_SESSION['usuario'])) {
        echo '<span class="sesion">', e($_SESSION['usuario']),
            ' · <a href="clave.php">Cambiar contraseña</a> · <a href="salir.php">Salir</a></span>';
    }
    echo '</header><main>';
}

function pie(): void
{
    echo '</main></body></html>';
}
