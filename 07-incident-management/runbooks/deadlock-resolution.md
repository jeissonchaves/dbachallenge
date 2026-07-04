# Runbook — Resolucion de Bloqueos Mutuos (Deadlocks) y Concurrencia (P1/P2)

Este runbook detalla el procedimiento para detectar, analizar, intervenir y mitigar bloqueos mutuos (deadlocks) e incidentes de alta contencion de bloqueos en el motor de base de datos PostgreSQL 16.

---

## 1. Metadatos del Runbook

- **Severidad:** P1 - Critico (si afecta el flujo principal de checkout) / P2 - Alto (degradacion)
- **Tiempo de Respuesta Objetivo (TTA):** < 15 minutos
- **Tiempo de Resolucion Objetivo (TTR):** < 1 hora
- **Responsable:** DBA On-Call

---

## 2. Fase 1 — Deteccion

### 2.1 Alertas y Sintomas
- Alertas de PMM/Grafana indicando un incremento en la tasa de deadlocks.
- Los logs de aplicacion muestran excepciones de tipo: `ERROR: deadlock detected` junto con el detalle de las transacciones participantes.
- Consultas en la aplicacion de e-commerce devuelven errores transaccionales en operaciones de insercion o actualizacion.

### 2.2 Formato de Logs en PostgreSQL
Cuando ocurre un deadlock, el motor lo registra en el archivo de log con la siguiente estructura:
```
ERROR:  deadlock detected
DETAIL:  Process 12345 waits for ShareLock on transaction 98765; blocked by process 54321.
	Process 54321 waits for ShareLock on transaction 98766; blocked by process 12345.
HINT:  See server log for query details.
CONTEXT:  while updating tuple (10,5) in relation "payments"
```

---

## 3. Fase 2 — Analisis del Grafo de Bloqueos

El DBA debe ejecutar la siguiente consulta para mapear la jerarquia de bloqueos y encontrar el proceso bloqueante raiz:

```sql
-- Identificar la cadena de sesiones bloqueantes en ejecucion
SELECT
    blocked.pid AS blocked_pid,
    blocked.usename AS blocked_user,
    blocked.application_name AS blocked_app,
    age(clock_timestamp(), blocked.query_start) AS blocked_duration,
    blocked.query AS blocked_query,
    blocking.pid AS blocking_pid,
    blocking.usename AS blocking_user,
    blocking.application_name AS blocking_app,
    blocking.query AS blocking_query
FROM pg_stat_activity AS blocked
JOIN pg_stat_activity AS blocking
    ON blocking.pid = ANY(pg_blocking_pids(blocked.pid))
WHERE cardinality(pg_blocking_pids(blocked.pid)) > 0
ORDER BY blocked_duration DESC;
```

---

## 4. Fase 3 — Intervencion y Mitigacion

**Nota sobre resolucion automatica:** PostgreSQL cuenta con un demonio de deteccion de deadlocks interno. Si dos sesiones se bloquean mutuamente de forma estricta, PostgreSQL abortara de forma automatica una de las dos transacciones transcurrido el tiempo definido en `deadlock_timeout` (por defecto 1 segundo), devolviendo el control a la otra.

### 4.1 Cuando interviene el DBA
El DBA debe intervenir cuando la aplicacion no maneja los reintentos de transaccion o cuando existen bloqueos de larga duracion que no son deadlocks ciclicos sino colas de espera lineales de gran escala.

### 4.2 Jerarquia de Cancelacion de Sesiones

1. **Intento de Cancelacion Graciosa (SIGINT):**
   Cancela la consulta en ejecucion de la sesion bloqueante raiz pero mantiene la conexion TCP del cliente abierta. Esto permite un rollback limpio a nivel de aplicacion:
   ```sql
   SELECT pg_cancel_backend(12345); -- Reemplace con el PID del bloqueador raiz
   ```
2. **Terminacion Forzada de Conexion (SIGTERM):**
   Si la sesion no responde a `pg_cancel_backend` despues de 30 segundos, aborte la conexion de forma definitiva:
   ```sql
   SELECT pg_terminate_backend(12345);
   ```

---

## 5. Fase 4 — Comunicacion con Stakeholders

### Plantilla de Alerta Inmediata (#incidents-p1)
> **[P1 - INCIDENTE DE CONCURRENCIA EN PROD]**
> **Timestamp:** [Hora UTC]
> **Componente:** Base de Datos `ecommerce` / Tabla `payments`
> **Sintoma:** Bloqueo detectado entre transacciones concurrentes de checkout.
> **Impacto:** Transacciones de pasarela abortadas de forma automatica.
> **DBA Accion:** pg_cancel_backend ejecutado sobre el proceso bloqueante raiz. Monitoreando recuperacion del flujo.

---

## 6. Fase 5 — Prevencion y Buenas Practicas de Diseno

Para evitar la ocurrencia de deadlocks en produccion, se deben aplicar las siguientes directrices de programacion:

1. **Orden Consistente de Bloqueos:** Asegurar que todos los procesos de la aplicacion actualicen las tablas en el mismo orden logico (e.g. siempre actualizar `orders` primero y `payments` despues).
2. **Indices en Llaves Foraneas (Foreign Keys):** La ausencia de indices en columnas de FK puede forzar bloqueos de tabla completos en cascada al realizar modificaciones.
   * *Query para encontrar FKs sin indices:*
     ```sql
     SELECT 
         c.conname AS fk_name,
         c.conrelid::regclass AS table_name,
         a.attname AS column_name
     FROM pg_constraint c
     JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY(c.conkey)
     WHERE c.contype = 'f'
       AND NOT EXISTS (
           SELECT 1 FROM pg_index i
           WHERE i.indrelid = c.conrelid
             AND c.conkey <@ i.indkey::int2[]
       )
     ORDER BY table_name;
     ```
3. **Establecer lock_timeout:** Configure un tiempo limite para evitar esperas infinitas de la aplicacion ante bloqueos de tablas:
   ```sql
   -- Timeout de 5 segundos para adquirir locks
   ALTER ROLE app_user SET lock_timeout = '5s';
   ```
