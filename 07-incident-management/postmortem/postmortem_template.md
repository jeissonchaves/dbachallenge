# Plantilla de Postmortem ITIL — [Nombre del Incidente]

## Metadatos del Incidente

| Parametro | Valor |
|---|---|
| ID del Incidente | INC-[AÑO]-[MES][DÍA]-[NÚMERO] |
| Fecha/Hora de Inicio | [YYYY-MM-DD HH:MM:SS UTC] |
| Fecha/Hora de Finalizacion | [YYYY-MM-DD HH:MM:SS UTC] |
| Duracion Total | [X minutos / horas] |
| Severidad | [P1 - Critico / P2 - Alto / P3 - Medio / P4 - Bajo] |
| Sistemas/Servicios Afectados | [Nombre de la base de datos, API, Frontend, etc.] |
| DBA Responsable | [Nombre del DBA On-Call] |
| Estado del Incidente | [Cerrado / Resuelto] |

---

## Resumen Ejecutivo

*Proporcione un resumen de alto nivel de lo que ocurrio, el impacto en la operacion del negocio, como se detecto el problema y las acciones tomadas para restaurar el servicio.*

---

## Linea de Tiempo del Incidente

*Cronologia detallada de los eventos clave desde la primera alerta hasta la resolucion y cierre.*

| Timestamp (UTC) | Evento / Accion | Responsable | Estado |
|---|---|---|---|
| [HH:MM] | Se dispara la alerta X / Se reporta la caida | [Sistema/Usuario] | Detectado |
| [HH:MM] | El DBA On-Call se conecta y comienza diagnostico | [DBA] | Investigando |
| [HH:MM] | Se identifica la causa raiz Y | [DBA] | Identificado |
| [HH:MM] | Se ejecuta la accion correctiva Z para restaurar | [DBA] | Mitigando |
| [HH:MM] | Se confirma servicio operativo y consistente | [DBA/QA] | Resuelto |
| [HH:MM] | Se completan tareas de limpieza y se cierra el ticket | [DBA] | Cerrado |

---

## Analisis de Causa Raiz (5 Whys)

*Metodologia de los 5 porques para identificar la causa raiz fundamental del incidente.*

1. **¿Por que [Sintoma principal / Caida]?**
   * *Respuesta:* ...
2. **¿Por que [Respuesta 1]?**
   * *Respuesta:* ...
3. **¿Por que [Respuesta 2]?**
   * *Respuesta:* ...
4. **¿Por que [Respuesta 3]?**
   * *Respuesta:* ...
5. **¿Por que [Respuesta 4 - Causa Raiz]?**
   * *Respuesta:* ...

* **Causa Raiz Definitiva:** [Breve descripcion cientifica/tecnica de la causa raiz]

---

## Impacto en Acuerdos de Nivel de Servicio (SLA)

*Evaluacion del impacto del incidente sobre los acuerdos de nivel de servicio acordados.*

| Metrica de SLA | Objetivo | Ocurrido | SLA Comprometido (SI/NO) |
|---|---|---|---|
| Disponibilidad Mensual | [e.g. 99.90% (43.8 min max)] | [e.g. 99.85%] | [SI/NO] |
| Tiempo de Respuesta (TTA) | [e.g. < 15 minutos] | [X minutos] | [SI/NO] |
| Tiempo de Resolucion (TTR) | [e.g. < 4 horas] | [X minutos] | [SI/NO] |

---

## Analisis de Impacto en el Negocio

*Describa el impacto cuantitativo y cualitativo en la empresa.*
- **Usuarios Afectados:** [Numero aproximado]
- **Transacciones Perdidas/Afectadas:** [Numero de transacciones fallidas]
- **Impacto Financiero Estimado:** [Monto en USD u otra moneda]
- **Impacto en Reputacion:** [Descripcion del impacto en la marca o clientes]

---

## Acciones Correctivas (Aplicadas de inmediato para mitigar)

*Acciones inmediatas ejecutadas durante el incidente para restaurar el servicio.*

| Accion | Responsable | Fecha de Completado | Estado |
|---|---|---|---|
| [Accion 1] | [Nombre] | [YYYY-MM-DD] | Completado |
| [Accion 2] | [Nombre] | [YYYY-MM-DD] | Completado |

---

## Acciones Preventivas (Medidas a mediano/largo plazo)

*Tareas planificadas para evitar la recurrencia del incidente.*

| Accion Preventiva | Responsable | Fecha Limite | Prioridad | Estado |
|---|---|---|---|---|
| [Accion 1] | [Nombre] | [YYYY-MM-DD] | [Alta/Media/Baja] | Pendiente |
| [Accion 2] | [Nombre] | [YYYY-MM-DD] | [Alta/Media/Baja] | Pendiente |

---

## Lecciones Aprendidas

- **Que salio bien:** [Puntos fuertes en la respuesta]
- **Que salio mal:** [Cuellos de botella, problemas de comunicacion o herramientas]
- **Que mejorar:** [Acciones especificas de mejora del proceso]

---

## Aprobacion del Documento

| Nombre | Rol | Firma | Fecha |
|---|---|---|---|
| [Nombre] | Lead DBA / System Architect | ______________ | [YYYY-MM-DD] |
| [Nombre] | CTO / VP of Engineering | ______________ | [YYYY-MM-DD] |
