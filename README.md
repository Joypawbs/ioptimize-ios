# Pulso

Monitor de rendimiento para iPhone hecho en **Swift + SwiftUI** con el diseño **Liquid Glass** (iOS 26 y 27).

## Qué mide

| Métrica | De dónde sale | Nota |
|---|---|---|
| CPU total y por núcleo | `host_processor_info` (diferencia de ticks entre lecturas) | La primera lectura no da % |
| CPU de Pulso | `task_threads` + `thread_info` | |
| Memoria | `host_statistics64` + `task_info(TASK_VM_INFO)` | |
| GPU | Metal: chip, familia, memoria de GPU de la app, prueba de rendimiento | iOS no publica el % de GPU |
| Cuadros por segundo | `CADisplayLink` | Solo en la pantalla de GPU |
| Batería | `UIDevice` + `ProcessInfo` (nivel, estado, bajo consumo, temperatura) | Ritmo calculado con cambios reales del nivel |
| Almacenamiento | `volumeAvailableCapacityForImportantUsage` | |

## Qué NO puede hacer (límites de iOS)

Ninguna app de la App Store puede ver el consumo por app, el % de GPU del sistema, la salud o los ciclos de la batería,
ni cerrar apps, liberar su RAM o activar el Modo de bajo consumo. Por eso **Optimizar** revisa los datos y te dice
qué está frenando el iPhone y en qué parte de Ajustes se arregla. No hay botones de «acelerar» falsos.

## Estructura

```
Pulso/App        PulsoApp (ciclo de vida, pestañas)
Pulso/Metrics    SystemMetrics (CPU/memoria/almacenamiento), GPUProbe (Metal), BatteryTracker, Monitor
Pulso/Optimize   Advisor (recomendaciones)
Pulso/UI         Glass (fondo, tarjetas, gráficas), Dashboard, detalles, Optimizar
```

## Compilar

Se genera con [XcodeGen](https://github.com/yonaskolb/XcodeGen): `xcodegen generate` y abrir `Pulso.xcodeproj`.
El CI (`.github/workflows/ios.yml`) compila una IPA sin firmar y saca capturas del simulador en cada push;
con una etiqueta `vX.Y.Z` crea el release.
