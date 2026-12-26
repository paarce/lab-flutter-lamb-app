# Icono de la app

Una "L" blanca gruesa con ondas de sonido sobre naranja `#FF6D00` (la L de lamb + la voz).

- `icono_completo.svg`: base de iOS, web (Icon-192/512, favicon) y del icono clásico de Android (API 24-25, con esquinas del 22 %).
- `android_primer_plano.svg` / `android_monocromo.svg`: capas del icono adaptable de Android (el dibujo ocupa ~50 % para respetar la zona segura; el monocromo es el de los iconos temáticos de Android 13+). El fondo es el color `ic_launcher_background`.
- `web_maskable.svg`: icono `maskable` del manifiesto web.

Regenerar los PNG (macOS, `brew install librsvg imagemagick`):

```bash
rsvg-convert -w 1024 icono_completo.svg -o full.png
# Android: foreground/monochrome a 108/162/216/324/432 px (mdpi..xxxhdpi), clásico a 48/72/96/144/192 px
# iOS: full.png a cada tamaño de AppIcon.appiconset, sin transparencia
# Web: full.png a 192/512 y favicon 64; web_maskable.svg a 192/512
```
