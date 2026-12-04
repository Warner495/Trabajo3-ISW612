<?php
// Trabajo 3 ISW-612 · R10 · Cualquier persona cambia su contraseña (también si venció)
require __DIR__ . '/lib.php';

$u = $_SESSION['usuario'] ?? $_SESSION['vencida'] ?? null;
if (!$u) {
    header('Location: index.php');
    exit;
}

$mensaje = '';
$ok = false;
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    revisar_csrf();
    $vieja = (string) ($_POST['actual'] ?? '');
    $nueva = (string) ($_POST['nueva'] ?? '');
    if ($nueva !== (string) ($_POST['nueva2'] ?? '')) {
        $mensaje = 'Las contraseñas nuevas no coinciden.';
    } else {
        [$ok, $motivo] = ipa_cambiar_clave($u, $vieja, $nueva);
        registrar('cambio de contraseña', $u, $ok ? 'ok' : "rechazado: $motivo");
        if ($ok && isset($_SESSION['vencida'])) {
            unset($_SESSION['vencida']);
            $_SESSION['aviso'] = 'Contraseña cambiada. Ya puede iniciar sesión.';
            header('Location: index.php');
            exit;
        }
        $mensaje = $ok ? 'Contraseña cambiada.' : match ($motivo) {
            'invalid-password' => 'La contraseña actual no es correcta.',
            default => 'El directorio rechazó la nueva contraseña: ' . $motivo,
        };
    }
}

encabezado('Cambiar contraseña');
?>
<section class="tarjeta angosta">
  <h1>Cambiar contraseña</h1>
  <?php if (isset($_SESSION['vencida'])): ?>
    <p class="aviso">La contraseña de <?= e($u) ?> venció. Cámbiela para continuar.</p>
  <?php endif; ?>
  <?php if ($mensaje): ?><p class="<?= $ok ? 'bien' : 'aviso' ?>"><?= e($mensaje) ?></p><?php endif; ?>
  <form method="post">
    <input type="hidden" name="csrf" value="<?= e(csrf()) ?>">
    <label>Contraseña actual <input name="actual" type="password" autocomplete="current-password" required></label>
    <label>Nueva contraseña <input name="nueva" type="password" autocomplete="new-password" required></label>
    <label>Repita la nueva <input name="nueva2" type="password" autocomplete="new-password" required></label>
    <p class="nota">Mínimo 12 caracteres (16 para TI), con mayúscula, minúscula y número, sin su usuario.</p>
    <button>Cambiar</button>
  </form>
  <p><a href="<?= isset($_SESSION['usuario']) ? 'panel.php' : 'index.php' ?>">Volver</a></p>
</section>
<?php pie();
