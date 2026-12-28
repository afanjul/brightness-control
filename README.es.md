<img src="docs/icon.png" width="96" alt="">

# Brightness Control

[English](README.md)

App nativa y muy ligera para la barra de menús de macOS. Cambia el brillo de la pantalla donde tienes el ratón, también en monitores externos.

- **Swift nativo.** Solo AppKit y frameworks del sistema. Sin Electron, sin dependencias y con menos de 800 líneas.
- **14 MB de memoria** en segundo plano, unos 26 MB después de abrir el menú.
- **0 % de CPU en reposo.** Reacciona a las teclas, no consulta nada cada cierto tiempo.
- **560 KB en disco**, y la mayor parte es el icono.

Medido con `footprint` y `ps` en un MacBook Pro M5 Pro con dos pantallas.

En el monitor externo cambia la retroiluminación real por DDC/CI, el protocolo del propio monitor. No pone una capa oscura encima.

<img src="docs/menu-es.png" width="300" alt="Menú con un control de brillo por pantalla">

## Uso

| Teclas | Qué hace |
|---|---|
| Subir o bajar brillo | Cambia la pantalla donde está el ratón |
| ⇧⌥ + subir o bajar brillo | Igual, con un paso cuatro veces menor |
| Bajar brillo en un monitor externo que ya está a 0, 4 veces seguidas o 1,2 s mantenida | Apaga solo ese monitor. Vuelve con subir brillo, con el ratón en él, o con su control del menú |
| ⌘ + bajar brillo | Apaga todas las pantallas. El Mac sigue trabajando |
| ⇧ o subir brillo, con las pantallas apagadas | Las enciende con el brillo que tenían, mínimo 10 % |

Con las pantallas apagadas también vale mover el ratón, salvo que lo desactives en el menú. Un roce no basta, y la app ignora el ratón y el teclado que simulan otros programas.

En el menú hay un control deslizante por pantalla, el tamaño del paso, el indicador en pantalla y la opción de abrir la app al iniciar sesión. Sale en inglés, o en español si tu Mac está en español.

Con las pantallas apagadas, la app impide que el Mac se suspenda por inactividad. No bloquea la sesión, y cerrar la tapa sí puede suspenderlo.

## Compatibilidad

Solo la he probado con un MacBook Pro M5 Pro y un HP Z22n G2. El código no tiene nada específico de ese monitor.

| Pantalla | Qué esperar |
|---|---|
| Monitor externo con DDC/CI | Debería funcionar. Algunos traen DDC/CI desactivado en su propio menú |
| Pantalla integrada | Funciona. Sus teclas de brillo las gestiona macOS |
| Monitores Apple | Deberían funcionar, con la misma API de Apple que la integrada |
| Teles | Muchas no tienen DDC/CI |
| DisplayLink y algunos hubs, docks y adaptadores | A menudo bloquean DDC/CI |
| Puerto HDMI integrado de los M1 y algunos M2 | Se sabe que no deja pasar DDC/CI. Usa USB-C |

No funciona en Mac con Intel.

**Apagar un monitor depende del modelo.** Alguno puede ignorar la orden, y alguno puede quedarse apagado hasta que pulses su botón. Pruébalo una vez estando delante antes de fiarte de noche.

Si pruebas otro monitor, abre un issue y cuenta cómo ha ido.

## Instalación

Necesitas un Mac con Apple Silicon, macOS 15 o posterior, y Xcode o sus Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/afanjul/brightness-control.git
cd brightness-control
./build.sh install
```

Luego activa Brightness Control en Ajustes del Sistema > Privacidad y seguridad > Accesibilidad. Sin ese permiso funciona el menú, pero no las teclas.

`build.sh` firma con tu certificado "Apple Development" si tienes uno. Sin certificado, macOS vuelve a pedir el permiso en cada compilación.

Cierra antes MonitorControl o cualquier otra app que capture las teclas de brillo.

## Cómo funciona

- `DDC.swift` habla con el monitor por I2C, en la dirección `0x37`. El brillo es el código `0x10` y el encendido el `0xD6`. Usa funciones privadas de IOKit, así que una versión futura de macOS podría romperlo.
- `Screen.swift` representa cada pantalla. En la interna usa DisplayServices, la API privada de Apple.
- `Keys.swift` captura las teclas de brillo, también F14 y F15, que es lo que envían teclados como el Logitech K760. Para verlas, la app recibe todas las pulsaciones, pero solo mira esas teclas y no guarda ninguna. Si macOS recibió la pulsación, también recibe el momento en que sueltas la tecla. Sin eso, el Centro de Control repite la tecla sin parar.
- `Night.swift` apaga las pantallas y recupera el brillo anterior, incluso si la app se cerró a oscuras.

Para cambiar el icono, edita `scripts/make-icon.swift` y ejecútalo con `swift scripts/make-icon.swift`.

## Licencia

[MIT](LICENSE)
