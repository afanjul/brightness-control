# Brightness Control

App de barra de menús para macOS que cambia el brillo de la pantalla donde tienes el ratón, también en monitores externos. Está escrita en Swift, sin dependencias.

En el monitor externo cambia la retroiluminación real por DDC/CI, el protocolo del propio monitor. No pone una capa oscura encima.

## Uso

| Teclas | Qué hace |
|---|---|
| Subir o bajar brillo | Cambia la pantalla donde está el ratón |
| ⇧⌥ + subir o bajar brillo | Igual, con un paso cuatro veces menor |
| Bajar brillo en un monitor externo que ya está a 0, 4 veces seguidas o 1,2 s mantenida | Apaga solo ese monitor. Vuelve con subir brillo, con el ratón en él, o con su control del menú |
| ⌘ + bajar brillo | Apaga todas las pantallas. El Mac sigue trabajando |
| ⇧ o subir brillo, con las pantallas apagadas | Las enciende con el brillo que tenían, mínimo 10 % |

Con las pantallas apagadas también vale mover el ratón, salvo que lo desactives en el menú. Un roce no basta, y la app ignora el ratón y el teclado que simulan otros programas.

En el menú hay un control deslizante por pantalla, el tamaño del paso, el indicador en pantalla y la opción de abrir la app al iniciar sesión.

Con las pantallas apagadas, la app impide que el Mac se suspenda por inactividad. No bloquea la sesión, y cerrar la tapa sí puede suspenderlo.

## Instalación

Necesitas un Mac con Apple Silicon, macOS 15 o posterior y Xcode.

```sh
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

Solo la he probado con un MacBook Pro M5 Pro y un HP Z22n G2.

Para cambiar el icono, edita `scripts/make-icon.swift` y ejecútalo con `swift scripts/make-icon.swift`.
