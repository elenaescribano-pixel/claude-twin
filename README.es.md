<div align="center">

  <img src="assets/banner.svg" alt="banner de claude-twin" width="100%" />

# 👯 claude-twin

**Dos cuentas de Claude, con la sesión iniciada a la vez, en un mismo Mac.**

Un solo script que crea una segunda copia de Claude Desktop, totalmente
separada: con su propio nombre, color de icono, sesión, historial y acceso a
carpetas.

[![CI](https://github.com/elenaescribano-pixel/claude-twin/actions/workflows/ci.yml/badge.svg)](https://github.com/elenaescribano-pixel/claude-twin/actions/workflows/ci.yml)
![macOS](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Bash](https://img.shields.io/badge/bash-3.2%2B-4EAA25?logo=gnubash&logoColor=white)
[![Licencia: MIT](https://img.shields.io/badge/licencia-MIT-blue.svg)](LICENSE)
![hecho para: macOS](https://img.shields.io/badge/hecho%20para-macOS-F97316?style=flat&labelColor=FFF3E6&color=F97316)

[English](README.md) · **Español**

</div>

---

## Por qué

Claude Desktop no tiene selector de cuentas. Si inicias sesión con otra cuenta,
se cierra la primera. Con una cuenta personal y otra del trabajo, te pasas el
día entrando y saliendo.

claude-twin te da dos apps separadas, **Claude** y **Claude Work**. Cada una
mantiene su sesión iniciada, y cambias entre ellas con ⌘Tab como con cualquier
otra app.

## Empezar

```bash
curl -fsSLO https://raw.githubusercontent.com/elenaescribano-pixel/claude-twin/main/claude-twin.sh
chmod +x claude-twin.sh
./claude-twin.sh create
```

Después abre **Claude Work** desde Spotlight e inicia sesión con tu otra cuenta.

> [!TIP]
> Si el navegador devuelve el inicio de sesión a la app equivocada, cierra la
> Claude original (⌘Q) mientras inicias sesión. Después pueden estar las dos
> abiertas.

> [!NOTE]
> El script modifica una app y la vuelve a firmar, así que léelo antes de
> ejecutarlo. Es un único archivo de bash.

## Comandos

| Comando | Qué hace |
| --- | --- |
| `create` | Crea la copia junto a `Claude.app` |
| `update` | La rehace desde la Claude actual (úsalo cuando Claude se actualice). Conserva tu sesión, historial e icono |
| `status` | Lista tus copias y avisa si alguna está desactualizada |
| `uninstall` | Mueve la copia a la Papelera. Con `--purge` también sus datos |

| Opción | Por defecto | |
| --- | --- | --- |
| `--name "…"` | `Claude Work` | Nombre de la app. Puedes crear las que quieras |
| `--color …` | `teal` | `teal` `blue` `purple` `green` `pink`, o un giro de tono en radianes |
| `--icon archivo.icns` | | Usa tu propio icono |
| `--no-icon` | | Mantiene el icono naranja original |
| `--no-open` | | No abre la app al terminar |

## Cómo funciona

1. **Copia.** Duplica `Claude.app` como `Claude Work.app`. La original no se toca.
2. **Su propia carpeta de datos.** El ejecutable real se renombra a `Claude.real` y en su lugar va un pequeño lanzador que siempre pasa `--user-data-dir`. La sesión, el historial y la configuración quedan en `~/Library/Application Support/Claude-Work`.
3. **Su propia identidad.** Un `CFBundleIdentifier` y un nombre visible nuevos hacen que macOS la trate como otra app. El icono es el original con otro tono de color.
4. **Nueva firma.** Al modificar la app se rompe la firma de Apple. Se vuelven a firmar todos los binarios de dentro hacia fuera, y cada uno conserva sus permisos (entitlements) originales.

## Qué arregla respecto a otras guías

| Problema | Causa | Solución |
| --- | --- | --- |
| 💥 La app se cierra al abrir: `FATAL: Unable to find helper app` | Cambiar `CFBundleName` hace que Electron busque `Claude Work Helper.app`, que no existe | Solo cambia el nombre visible y `CFBundleName` sigue siendo `Claude` |
| 📁 La copia no puede abrir carpetas ni usar Cowork | Al volver a firmar se pierden los permisos, incluido `com.apple.security.virtualization`, que necesita la máquina virtual de carpetas | Cada binario se firma con **sus propios** permisos. Solo se quitan los cuatro que exigen el equipo de Apple de Anthropic |

## A tener en cuenta

- **Actualizaciones.** El actualizador de Claude solo actualiza la app original. Tras cada actualización, ejecuta `./claude-twin.sh update`. `status` te avisa cuando toca.
- **Llavero.** Los permisos ligados al equipo de Anthropic (llavero, passkeys) no se pueden conservar. La copia funciona igual, pero alguna función de llave física puede fallar.
- **Permisos de carpetas.** La primera vez que la copia use Escritorio, Documentos o Descargas, macOS te lo volverá a preguntar. Pulsa *Permitir*.

## Desinstalar

```bash
./claude-twin.sh uninstall --name "Claude Work"          # conserva sus datos
./claude-twin.sh uninstall --name "Claude Work" --purge  # también los manda a la Papelera
```

## Aviso

Herramienta no oficial de la comunidad, sin relación con Anthropic. "Claude"
es una marca de Anthropic. Solo modifica una copia de la app en tu propio Mac
y nunca toca la original. Úsala bajo tu responsabilidad.

<div align="center"><sub>MIT © Elena Escribano Arranz</sub></div>
