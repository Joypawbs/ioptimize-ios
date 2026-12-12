# Ícono «Pulso»

Un chip con una línea de pulso. Tres SVG de 1024x1024, sin esquinas redondeadas (iOS pone la máscara):

- `icono-claro.svg`: fondo degradado #34E5C0 → #3D7BFF, chip y patitas blancos, pulso #0B1026.
- `icono-oscuro.svg`: fondo #0B1026, chip y patitas con degradado #34E5C0 → #5B9BFF, pulso blanco.
- `icono-tintado.svg`: fondo negro, chip blanco, patitas gris claro, pulso blanco (iOS lo colorea).

Medidas: chip de 492 px centrado, esquinas de 104 px y borde de 56 px; 3 patitas de 90x44 px por lado,
centradas en 412, 512 y 612; pulso de 50 px de grosor con puntas redondeadas.

Los PNG de `iOptimize/Assets.xcassets/AppIcon.appiconset` salen de estos SVG renderizados a 1024 px con Chrome sin ventana
(`chrome --headless=new --window-size=1024,1024 --screenshot=salida.png archivo.svg`) y se guardan sin canal alfa
(la App Store no acepta transparencia en el ícono). Se revisaron a 60, 40 y 29 pt, a 1x y 3x.
