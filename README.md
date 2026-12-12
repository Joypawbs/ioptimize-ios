# iOptimize

Monitor de rendimiento para iPhone hecho en **Swift + SwiftUI** con el diseño **Liquid Glass** (iOS 26 y 27).

## Qué mide

| Métrica | De dónde sale | Nota |
|---|---|---|
| CPU total y por núcleo | `host_processor_info` (diferencia de ticks entre lecturas) | La primera lectura no da % |
| CPU de iOptimize | `task_threads` + `thread_info` | |
| Memoria | `host_statistics64` + `task_info(TASK_VM_INFO)` | |
| GPU | Metal: chip, familia, memoria de GPU de la app, prueba de rendimiento | iOS no publica el % de GPU |
| Cuadros por segundo | `CADisplayLink` | Solo en la pantalla de GPU |
| Batería | `UIDevice` + `ProcessInfo` (nivel, estado, bajo consumo, temperatura) | Ritmo calculado con cambios reales del nivel |
| Almacenamiento | `volumeAvailableCapacityForImportantUsage` | |
| Tiempo sin reiniciar | `sysctl kern.boottime` (respaldo: `ProcessInfo.systemUptime`) | systemUptime no cuenta el tiempo dormido |
| Ficha del dispositivo | `utsname`, Metal, `UIDevice` | El modelo se muestra como identificador («iPhone17,1») |
| Historial | SwiftData: una muestra por minuto con la app abierta (batería, temperatura, memoria, espacio); exportable en CSV | Se borra sola a los 30 días |
| Widget | Pequeño y mediano (también en StandBy), y círculo y rectángulo en la pantalla bloqueada: batería, espacio libre y temperatura de la última medición (App Group) | El widget no mide: muestra cuándo se midió |
| Siri y Atajos | App Intent «Estado del iPhone» con el resumen del Advisor; frases en español e inglés | Sin historial de CPU, esa regla no aplica |
| Informe | Texto y PDF (ImageRenderer) con el estado y las recomendaciones, por ShareLink | Solo sale del iPhone si tú lo envías |
| Pruebas › Diagnóstico | Hardware (píxeles, multitáctil, altavoces y micrófono, vibración, cámaras) y Sensores (acelerómetro, giroscopio, brújula, barómetro, GPS, micrófono, Face ID), una prueba por pantalla; tú marcas «funciona» o «falla» | Cada permiso se pide solo al abrir su prueba |
| Rendimiento | CPU (un núcleo y todos), GPU (cálculo y memoria) y almacenamiento (archivo de 512 MB); puntuación por media geométrica guardada en SwiftData | Solo compara con pruebas anteriores de este iPhone; sin cifras de otros modelos |
| Nota del iPhone | 0 a 100 en Hoy: resta por temperatura, espacio, memoria, días sin reiniciar y descarga, con los umbrales del Advisor | Muestra las tres razones que más pesan |
| Centro de control | Dos controles (ControlWidget): abrir Hoy o empezar la prueba de rendimiento, con un App Intent | El destino pasa por el App Group |
| Recordatorio de reinicio | Notificación local (UNUserNotificationCenter) a los 7, 14 o 30 días del arranque | Opcional; el permiso se pide al activarlo |
| Velocidad de carga | % por minuto entre cambios reales del nivel al cargar, por debajo del 80 % | Lenta < 0,4 %/min, rápida ≥ 1 %/min (umbrales de la app) |
| Red | NWPathMonitor: Wi-Fi, datos móviles o cable; red costosa; modo de datos reducidos | Solo lee el estado; no manda nada |
| Calor sostenido | 5 min de carga en la GPU; cada 10 s anota thermalState y Mop/s, y compara el final con el inicio | Pantalla encendida durante la prueba |
| Actividad en vivo | ActivityKit en la pantalla bloqueada y la Dynamic Island mientras corren la prueba de rendimiento o la de calor | Local, sin push; se apaga en Ajustes › iOptimize |
| Prueba de internet | Latencia, descarga y subida con URLSession contra speed.cloudflare.com | Opcional y desactivada hasta que la inicias; único uso de la red junto con iCloud |
| Seguridad | LAContext: si hay código de bloqueo y Face ID o Touch ID configurado, con enlace a Ajustes | Solo consulta; no pide autenticarse |
| Fotos | PhotoKit: duplicadas (dHash entre las 2.000 más recientes), capturas de más de 30 días y videos de más de 100 MB | Borrar siempre pasa por la confirmación de iOS |
| Contactos | Contacts: duplicados de la misma cuenta por nombre, teléfono o correo | Se unen solo si confirmas cada grupo |
| Antes y después de actualizar | Guarda la versión de iOS en cada muestra y prueba; compara descarga, temperatura media y puntuación de la versión anterior y la actual | Solo con datos de los últimos 30 días |
| Batería por hora | Swift Charts con la descarga media a cada hora del día, desde el historial | Horas con menos de 15 min medidos no se muestran |
| Avisos | Descarga o temperatura fuera de tu promedio de 30 días (media + 2 desviaciones) | Compara solo con tu propio historial |
| Comprar o vender | Hardware, sensores y rendimiento seguidos, y un PDF con el informe más esos resultados | Lo de hardware y sensores lo marca quien hace la prueba |
| iCloud | SwiftData con CloudKit privado; opcional y apagado por defecto | Solo en compilaciones firmadas con un equipo de Apple |
| Navegación 2.0 | Cuatro pestañas: Hoy, Pruebas (rendimiento, calor, internet, hardware y sensores), Historial y Consejos | — |
| Hoy 2.0 | Anillo con la nota y sus tres razones; tarjetas de CPU, memoria, batería y temperatura con el último minuto; fila de consejo | La GPU en vivo pasó a Pruebas |
| Historial 2.0 | Pestaña propia con selector Día, Semana y Mes; patrones por hora del periodo y comparación antes y después de actualizar | — |
| Tipografía 2.0 | Cifras en SF Pro Rounded con ancho fijo, un solo título grande por pantalla y Dynamic Type en lo demás | — |

La primera vez sale una bienvenida de 2 pantallas. La app tiene etiquetas de VoiceOver en anillos y gráficas, se adapta a
Dynamic Type y usa superficies sólidas cuando está activo «Reducir transparencia».

## Qué NO puede hacer (límites de iOS)

Ninguna app de la App Store puede ver el consumo por app, el % de GPU del sistema, la salud o los ciclos de la batería,
ni cerrar apps, liberar su RAM o activar el Modo de bajo consumo. Por eso **Consejos** revisa los datos y te dice
qué está frenando el iPhone y en qué parte de Ajustes se arregla. No hay botones de «acelerar» falsos.

## Ícono

El logo «Pulso»: un chip con una línea de pulso, en versiones clara, oscura y tintada (SVG en `diseno/`, ver `diseno/LEEME.md`).

## Privacidad

Todo se mide y se queda en el teléfono. Hay dos excepciones, las dos opcionales. Una es la **prueba de internet**, que solo corre si la inicias y descarga y sube bytes de relleno a speed.cloudflare.com (Cloudflare ve tu IP, como cualquier web; no se manda ningún dato tuyo). La otra es la **copia en iCloud**, apagada por defecto: si la activas, el historial y las pruebas se copian a tu base privada de CloudKit, que solo tú puedes ver. El manifiesto la declara como datos de rendimiento no vinculados a ti, solo para que la app funcione. La IPA sin firmar no puede usar iCloud (hace falta firmarla con un equipo de Apple). `iOptimize/PrivacyInfo.xcprivacy`
declara que no se rastrea, lo que copia la opción de iCloud, y los motivos de las APIs que lo piden (espacio en disco,
hora de arranque y UserDefaults).

## Estructura

```
iOptimize/App        iOptimizeApp (ciclo de vida, pestañas)
iOptimize/Metrics    SystemMetrics (CPU/memoria/almacenamiento), GPUProbe (Metal), BatteryTracker, Monitor
iOptimize/Optimize   Advisor (recomendaciones)
iOptimize/UI         Glass (fondo, tarjetas, gráficas), Hoy, detalles, Consejos
```

## Compilar

Se genera con [XcodeGen](https://github.com/yonaskolb/XcodeGen): `xcodegen generate` y abrir `iOptimize.xcodeproj`.
El CI (`.github/workflows/ios.yml`) compila una IPA sin firmar y saca capturas del simulador en cada push;
con una etiqueta `vX.Y.Z` crea el release.
