# Runbook — Consultas de Larga Duracion y Lentitud General (P2)

Este runbook proporciona el protocolo estandar para detectar, diagnosticar y mitigar consultas lentas o de larga duracion que saturan los recursos de CPU/Memoria o bloquean otros procesos en el entorno de produccion.

---

## 1. Metadatos del Runbook

- **Severidad:** P2 - Alto (Degradacion del Servicio / Latencia Elevada)
- **Tiempo de Respuesta Objetivo (TTA):** < 30 minutos
- **Tiempo de Resolucion Objetivo (TTR):** < 2 horas
- **Responsable:** DBA On-Call

---

## 2. Fase 1 — Deteccion de Consultas Activas

### 2.1 Sintomas de Lentitud
- Incremento en el consumo de CPU o I/O de disco por encima del 80% en el panel de PMM.
- Reportes de usuarios sobre lentitud en la carga de vistas o busquedas de productos.
- Transacciones encoladas esperando respuestas del motor de base de datos.

### 2.2 Consulta de Diagnostico de Sesiones Activas
Ejecute la siguiente consulta para identificar procesos de usuario que lleven mas de 5 minutos en ejecucion activa (excluyendo procesos internos de PostgreSQL):

```sql
SELECT
    pid,
    usename,
    application_name,
    client_addr,
    state,
    wait_event_type,
    wait_event,
    age(clock_timestamp(), query_start) AS duration,
    query
FROM pg_stat_activity
WHERE state NOT IN ('idle', 'idle in transaction (aborted)')
  AND query_start < now() - INTERVAL '5 minutes'
  AND pid <> pg_backend_pid()
ORDER BY duration DESC;
```

---

## 3. Fase 2 — Analisis del Plan de Ejecucion

### 3.1 Identificacion de Wait Events
Preste atencion a las columnas `wait_event_type` y `wait_event`:
- **Wait Event Type: `Lock`:** La consulta no esta consumiendo CPU; esta esperando que otra sesion libere un lock. Revise el runbook de deadlocks.
- **Wait Event Type: `IO`:** La consulta esta esperando lecturas/escrituras en disco. Comunmente indica escaneo secuencial de tablas grandes por falta de indices (`Seq Scan`).
- **Wait Event Type: `CPU` (o vacio):** La consulta esta ejecutando operaciones de ordenamiento intensivas o calculos matematicos complejos.

### 3.2 Analisis del Plan en Staging
**REGLA DE ORO:** Nunca ejecute `EXPLAIN ANALYZE` sobre sentencias de escritura (`INSERT`, `UPDATE`, `DELETE`) en el entorno de produccion, ya que esto ejecuta la sentencia realmente.

1. Copie el texto de la consulta lenta identificada.
2. Trasladese al entorno de **Staging** (el cual cuenta con la misma estructura y volumen indexado similar).
3. Ejecute la consulta precedida de los parametros de analisis de buffers:
   ```sql
   EXPLAIN (ANALYZE, BUFFERS, COSTS, VERBOSE)
   SELECT * FROM customers WHERE customer_state = 'SP'; -- Reemplace con la query real
   ```
4. Identifique cuellos de botella:
   - Presencia de `Seq Scan` en tablas grandes (> 100K filas).
   - Altas lecturas de bloques de disco (`Buffers: shared read`).
   - Uso de espacio temporal en disco para ordenamientos (`Sort Method: external merge disk`).

---

## 4. Fase 3 — Intervencion Escalonada

Siga este orden de intervencion para restaurar la estabilidad de los recursos:

1. **Cancelar la sesion de forma limpia (SIGINT):**
   ```sql
   SELECT pg_cancel_backend(12345); -- Reemplace con el PID de la consulta lenta
   ```
2. **Terminar la conexion de forma forzada (SIGTERM):**
   Solo si la cancelacion no responde despues de 30 segundos:
   ```sql
   SELECT pg_terminate_backend(12345);
   ```
3. **Creacion de indices de emergencia:**
   Si la consulta lenta es critica y requiere un nuevo indice, creelo utilizando la palabra clave `CONCURRENTLY` para evitar bloquear los procesos de insercion/actualizacion de la aplicacion:
   ```sql
   CREATE INDEX CONCURRENTLY idx_customer_search 
   ON customers(customer_state);
   ```

---

## 5. Fase 4 — Comunicacion y Prevencion

### 5.1 Establecer limites maximos de ejecucion
Evite que consultas de desarrollo mal disenadas afecten la base de datos de produccion de forma indefinida configurando timeouts por rol o base de datos:

```sql
-- Limitar el tiempo maximo de cualquier query de la aplicacion a 5 minutos
ALTER ROLE app_user SET statement_timeout = '300s';

-- Limitar el tiempo de sesiones inactivas que mantienen transacciones abiertas
ALTER ROLE app_user SET idle_in_transaction_session_timeout = '60s';
```

### 5.2 Analisis proactivo con pg_stat_statements
Consulte las consultas mas costosas historicamente una vez por semana para optimizarlas de forma proactiva:
```sql
SELECT 
    query, 
    calls, 
    total_exec_time / 1000 AS total_seconds,
    mean_exec_time AS avg_ms
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 5;
```
