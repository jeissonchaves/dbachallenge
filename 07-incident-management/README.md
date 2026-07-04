# Seccion 7 — Soporte 24/7 e Incidencias Criticas

Esta seccion responde a los requerimientos de la prueba tecnica de DBA sobre gestion de incidentes criticos, soporte 24/7 y planes de resolucion ante caidas de servicio, bloqueos (deadlocks) e inconsistencias, alineados bajo el marco metodologico de mejores practicas ITIL.

Como hilo conductor, los documentos utilizan un caso de estudio real y detallado: una caida critica P1 ocurrida un domingo a las 03:47 AM debido a la saturacion de la particion de datos por el Write-Ahead Log (WAL), analizada e intervenida bajo estandares corporativos de administracion de base de datos.

---

## Indice de Archivos y Entregables

| Archivo / Carpeta | Tipo | Descripcion |
|---|---|---|
| [runbooks/](./runbooks/) | Directorio | Guias operacionales de resolucion de incidentes criticos paso a paso. |
| ├─ [db-unreachable.md](./runbooks/db-unreachable.md) | Runbook | Diagnostico y resolucion ante perdida de acceso al motor de BD (disco lleno). |
| ├─ [connection-exhaustion.md](./runbooks/connection-exhaustion.md) | Runbook | Mitigacion ante saturacion de conexiones y arquitectura con PgBouncer. |
| ├─ [data-corruption.md](./runbooks/data-corruption.md) | Runbook | Analisis ante corrupcion fisica de bloques o logica de constraints. |
| ├─ [deadlock-resolution.md](./runbooks/deadlock-resolution.md) | Runbook | Deteccion, analisis del grafo de locks e intervencion ante deadlocks. |
| └─ [long-running-query.md](./runbooks/long-running-query.md) | Runbook | Diagnostico de queries lentas con EXPLAIN y politicas preventivas. |
| [scripts/](./scripts/) | Directorio | Scripts SQL reutilizables para diagnostico activo en DBeaver o CLI. |
| ├─ [detect_deadlocks.sql](./scripts/detect_deadlocks.sql) | Script SQL | Consulta del grafo de locks y cadenas de bloqueo activas. |
| ├─ [detect_long_queries.sql](./scripts/detect_long_queries.sql) | Script SQL | Identificacion de sesiones activas > 5 min e historico de pg_stat_statements. |
| └─ [kill_blocking_queries.sql](./scripts/kill_blocking_queries.sql) | Script SQL | Utilidad de cancelacion (SIGINT/SIGTERM) segura excluyendo procesos del sistema. |
| [postmortem/](./postmortem/) | Directorio | Documentacion de cierre de incidentes e investigacion de causa raiz. |
| ├─ [postmortem_template.md](./postmortem/postmortem_template.md) | Plantilla | Estructura ITIL estandar para postmortem reutilizable. |
| └─ [example_postmortem_db_outage.md](./postmortem/example_postmortem_db_outage.md) | Postmortem | Informe completo del incidente real de caida por disco lleno. |
| [docs/](./docs/) | Directorio | Marco de gobierno ITIL y politicas organizacionales. |
| └─ [itil-incident-process.md](./docs/itil-incident-process.md) | Guia | Proceso de Incidentes, Problemas, Cambios y Matriz de Escalacion. |

---

## Resumen de Severidades y Runbooks

El equipo de operacion aplica los siguientes runbooks en funcion del nivel de severidad e impacto determinado al momento de reportar la alerta:

| Incidente | Severidad | Tiempo Limite de Respuesta (TTA) | Runbook Recomendado |
|---|---|---|---|
| Base de datos caida / `Connection refused` | **P1 - Critico** | < 15 minutos | [db-unreachable.md](./runbooks/db-unreachable.md) |
| Error `sorry, too many clients already` | **P1 - Critico** | < 15 minutos | [connection-exhaustion.md](./runbooks/connection-exhaustion.md) |
| Bloques corruptos / `invalid page header` | **P1 - Critico** | < 15 minutos | [data-corruption.md](./runbooks/data-corruption.md) |
| Bloqueo mutuo entre hilos de checkout | **P2 - Alto** | < 30 minutos | [deadlock-resolution.md](./runbooks/deadlock-resolution.md) |
| Alertas de latencia elevada en consultas | **P2 - Alto** | < 30 minutos | [long-running-query.md](./runbooks/long-running-query.md) |

---

## Consultas de Diagnostico Rapido en Produccion

Durante la gestion de un incidente de contencion de recursos, el primer interviniente puede ejecutar los scripts SQL contenidos en `/scripts` para aislar el problema de inmediato:

### Identificar la cadena de bloqueos (Bloqueador Raiz)
```sql
SELECT
    blocked.pid AS blocked_pid,
    blocked.query AS blocked_query,
    blocking.pid AS blocking_pid,
    blocking.query AS blocking_query,
    age(clock_timestamp(), blocked.query_start) AS wait_duration
FROM pg_stat_activity blocked
JOIN pg_stat_activity blocking ON blocking.pid = ANY(pg_blocking_pids(blocked.pid))
WHERE cardinality(pg_blocking_pids(blocked.pid)) > 0
ORDER BY wait_duration DESC;
```

### Cancelar de forma segura una sesion bloqueante
```sql
-- Reemplazar PID con el identificador del bloqueador raiz obtenido en la consulta anterior
SELECT pg_cancel_backend(PID_BLOQUEANTE_RAIZ);
```
