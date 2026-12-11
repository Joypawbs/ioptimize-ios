# Ícono

- `../ioptimize-logo-medidor.svg`: original (1024x1024, sin esquinas; iOS las redondea).
- `icono-oscuro.svg`: sin fondo, para el modo oscuro de iOS 26 (el sistema pone el fondo oscuro).
- `icono-tintado.svg`: sin fondo y en grises, para el modo tintado (el sistema lo colorea).

Los PNG de `iOptimize/Assets.xcassets/AppIcon.appiconset` salen de estos SVG renderizados a 1024 px con Chrome sin ventana:
`chrome --headless=new --default-background-color=00000000 --window-size=1024,1024 --screenshot=salida.png archivo.svg`.
El claro se guarda sin canal alfa (la App Store no acepta transparencia en el ícono principal).
