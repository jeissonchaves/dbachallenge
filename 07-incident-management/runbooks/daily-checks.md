# Runbook — Lista de Chequeo Diario (Daily Checks) del DBA

Este runbook define las tareas rutinarias de inspeccion, monitoreo y auditoria preventiva que el DBA de guardia debe realizar cada mañana para asegurar la estabilidad, performance y continuidad de la base de datos de produccion.

---

## 1. Rutina de Monitoreo en PMM (Grafana)

El DBA debe revisar el dashboard global de PMM y validar las siguientes metricas clave:

- [ ] **Consumo de CPU:** Validar que el promedio se mantenga por debajo del 70%. Picos aislados son normales, pero una meseta constante indica queries sin indices o bloqueos.
- [ ] **Memoria RAM y Swap:** Confirmar que la memoria libre sea superior al 10% y que el uso de swap sea cero o minimo. El uso de swap indica sobre-asignacion de memoria de PostgreSQL (`shared_buffers` o `work_mem` muy elevados).
- [ ] **Espacio en Disco:** Confirmar que el uso del disco principal de datos sea menor al 75%. Un crecimiento repentino indica acumulacion de WAL (falla del archivado) o creacion excesiva de archivos temporales por ordenamientos en disco.
- [ ] **Conexiones Activas:** Verificar que el total de conexiones concurrentes no supere el 80% de `max_connections` (o que el pool de PgBouncer este dentro de los limites saludables).

---

## 2. Diagnostico Preventivo via SQL

El DBA debe conectarse a la base de datos y ejecutar el siguiente script de diagnostico consolidado:

```sql
-- 2.1 Verificar el estado del Autovacuum y Tuplas Muertas
-- Identifica si hay tablas calientes con un porcentaje alto de tuplas muertas esperando limpieza.
SELECT 
    schemaname, 
    relname AS table_name, 
    n_dead_tup AS dead_tuples, 
    n_live_tup AS live_tuples,
    round(100 * n_dead_tup::numeric / nullif(n_dead_tup + n_live_tup, 0),2) as dead_tuple_ratio,
    last_vacuum, 
    last_autovacuum
FROM pg_stat_user_tables
WHERE (n_dead_tup + n_live_tup) > 1000
ORDER BY dead_tuple_ratio DESC
LIMIT 5;

-- 2.2 Validar que no existan indices marcados como invalidos
-- Un indice invalido (indisvalid = false) ocurre por fallos en CREATE INDEX CONCURRENTLY.
-- Consume espacio en disco y ralentiza las escrituras sin ser utilizado por el optimizador.
SELECT 
    indrelid::regclass AS table_name,
    indexrelid::regclass AS index_name,
    indisvalid
FROM pg_index 
WHERE NOT indisvalid;

-- 2.3 Chequear la latencia y volumen de consultas lentas
-- Muestra el historico de consultas que mas tiempo de CPU han consumido.
SELECT 
    query, 
    calls, 
    round(total_exec_time::numeric / 1000, 2) AS total_seconds,
    round(mean_exec_time::numeric, 2) AS avg_ms
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 5;
```

---

## 3. Validacion de Backups y Continuidad

- [ ] **Chequeo de WAL Archiving:**
  Validar que el archivado de logs de transaccion este funcionando sin retrasos ni colas pendientes:
  ```sql
  -- Si el conteo de archivos en pg_wal/archive_status/*.ready es muy alto, el archivador esta fallando.
  SELECT count(*) AS pending_wal_archives 
  FROM pg_ls_dir('pg_wal/archive_status') 
  WHERE pg_ls_dir LIKE '%.ready';
  ```
- [ ] **Sincronizacion de Backup Físico:**
  Verificar en los logs del servidor de backups (e.g. pgBackRest o S3) que el respaldo del dia anterior se completo sin errores y coincide en tamaño con los datos reales.
  ```sql
  -- Verificar la fecha y hora del ultimo backup base registrado en Postgres
  SELECT pg_postmaster_start_time() AS last_startup_time;
  ```

---

## 4. Registro y Notificacion

Al finalizar la revision (aproximadamente a las 09:00 AM local), el DBA debe publicar un resumen de estado en el canal de Slack `#db-ops` con el siguiente formato:

> **[DAILY CHECK DATABASE OK]** - 2026-07-04
> - **CPU / RAM / Disk:** 15% / 68% / 31% (Saludable)
> - **Conexiones Activas:** 18 / 100 (Max)
> - **Backups:** Ultimo full verificado en S3 (Tamaño: 840 MB). WAL Archiving sin retraso.
> - **Locks / Bloqueos:** Cero bloqueos de larga duracion detectados.
> - **Observaciones:** El autovacuum realizo limpieza programada en la tabla `payments` a las 04:12 AM con exito.
