# Sección 5 - Automatización y Scripting

Esta sección contiene la implementación, los detalles de programación y el modelo de integración CI/CD correspondientes al Punto 5 de la Evaluación Técnica de DBA.

---

## Índice de Requisitos y Entregables

| Requisito | Tipo | Ubicación del Entregable |
|-----------|------|--------------------------|
| 1. Script Python DBA Toolkit (`dba_toolkit.py`) | Código del Script | Script: [dba_toolkit.py](./scripts/dba_toolkit.py) <br> Script de backup: [backup.py](../03-backup-recovery/scripts/backup.py) |
| 2. Programación con Cron, Logging y Verificación | Configuración + Guía | Configuración cron: [Ver Punto 2 a continuación](#punto-2---programación-con-cron-logging-y-verificación) |
| 3. Flujo de Integración de Migraciones de Base de Datos en CI/CD | Metodología | Detalles del flujo: [Ver Punto 3 a continuación](#punto-3---administración-de-bd-en-pipelines-cicd) |

---

## Punto 1 - Script Python DBA Toolkit

El stack de automatización en la instancia EC2 de base de datos consiste en dos scripts Python especializados:
1. **`backup.py` (Sección 3):** Gestiona los backups físicos base y la verificación del archivado WAL.
2. **`dba_toolkit.py` (Sección 5):** Ejecuta tareas de mantenimiento de la base de datos y reporta el estado directamente a Slack.

El toolkit realiza tres tareas centrales de mantenimiento de base de datos:
1. **Verificación de Integridad de la Base de Datos:** Consulta `pg_index` para identificar índices inválidos o corruptos (`indisvalid = false`) resultantes de construcciones concurrentes de índices que fallaron.
2. **Reporte de Tamaño y Utilización de Tablas:** Retorna el tamaño total de la base de datos `ecommerce` y lista las 10 tablas con mayor utilización en disco.
3. **Detección de Índices No Utilizados:** Consulta `pg_stat_user_indexes` en busca de índices con cero escaneos (`idx_scan = 0`), excluyendo claves primarias y restricciones de unicidad.

### 1.1 Consulta SQL de Verificación de Integridad
```sql
SELECT 
    indrelid::regclass::text AS table_name,
    indexrelid::regclass::text AS index_name
FROM pg_index 
WHERE indisvalid = false;
```

### 1.2 Consulta SQL de Tamaño de Tablas
```sql
SELECT
    relname AS table_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) AS total_size,
    pg_total_relation_size(c.oid) AS size_bytes
FROM pg_class c
LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind = 'r'
ORDER BY pg_total_relation_size(c.oid) DESC
LIMIT 10;
```

### 1.3 Consulta SQL de Detección de Índices No Utilizados
```sql
SELECT
    relname AS table_name,
    indexrelname AS index_name,
    idx_scan
FROM pg_stat_user_indexes
WHERE idx_scan = 0
  AND indexrelname NOT IN (
      SELECT conname FROM pg_constraint WHERE contype IN ('p', 'u')
  )
ORDER BY relname, indexrelname;
```

### 1.4 Integración de Notificaciones via Slack Webhook
El script formatea los resultados de las tres verificaciones en un payload Markdown estructurado y lo publica en el Slack Incoming Webhook. Si ocurre un error de conexión a la base de datos o una excepción en tiempo de ejecución, envía una `CRITICAL ALERT` al canal.

### 1.5 Evidencia

![Notificación de Slack mostrando la ejecución exitosa del DBA Toolkit](./screenshots/01-slack-toolkit-notification.png)

---

## Punto 2 - Programación con Cron, Logging y Verificación

La ejecución de los scripts está automatizada mediante el daemon `cron` del sistema operativo, configurado bajo el usuario `postgres` en el host EC2.

### 2.1 Configuración del Crontab
```
# 1. Backup base completo todos los domingos a la 01:00 AM
0 1 * * 0 python3 /var/lib/pgsql/scripts/backup.py full >> /var/lib/pgsql/postgres_backup.log 2>&1

# 2. Verificación diaria de sincronización del archivado WAL a la 01:00 AM (lunes a sábado)
0 1 * * 1-6 python3 /var/lib/pgsql/scripts/backup.py wal-switch >> /var/lib/pgsql/postgres_backup.log 2>&1

# 3. DBA Toolkit semanal (verificación de integridad, sizing, índices no utilizados) todos los lunes a las 00:00 AM
0 0 * * 1 python3 /var/lib/pgsql/scripts/dba_toolkit.py >> /var/lib/pgsql/dba_toolkit.log 2>&1
```

![Configuración del crontab del usuario postgres en el host EC2](./screenshots/02-crontab-configuration.png)

### 2.2 Configuración de Logging
Todas las salidas y flujos de error (`2>&1`) se agregan a archivos de log en `/var/lib/pgsql/`. El logger de Python utiliza una configuración de doble handler para imprimir logs estructurados tanto en stdout como en `/var/lib/pgsql/dba_toolkit.log`.

### 2.3 Procedimientos de Verificación

1. **Revisar los Archivos de Log de Salida:**
   ```bash
   tail -n 20 /var/lib/pgsql/dba_toolkit.log
   ```
   Patrón de log esperado ante una ejecución exitosa:
   `2026-07-04 03:08:37,565 [INFO] DBA Toolkit started.`
   `2026-07-04 03:08:38,201 [INFO] Slack notification delivered successfully.`
   `2026-07-04 03:08:38,203 [INFO] DBA Toolkit completed.`

![Archivo de log del DBA Toolkit con el registro de ejecución](./screenshots/03-dba-toolkit-log.png)

2. **Inspeccionar el Log de Ejecución de Cron del SO:**
   ```bash
   sudo grep -i cron /var/log/cron | grep dba_toolkit
   sudo journalctl -u crond | grep dba_toolkit
   ```

3. **Estado del Canal de Slack:** Confirmar la recepción del resumen de ejecución semanal en el canal de Slack.

---

## Punto 3 - Administración de BD en Pipelines CI/CD

Integrar la administración de bases de datos y los scripts de migración en un pipeline CI/CD garantiza el enfoque **Database-as-Code** y previene la ejecución manual e insegura de SQL en entornos de producción.

### 3.1 Flujo del Pipeline de Migraciones

```mermaid
graph TD
    A["El desarrollador hace commit del archivo de migración DDL"] --> B["Apertura de Pull Request hacia la rama main"]
    B --> C["CI Pipeline: Linting (sqlfluff)"]
    C --> D["CI Pipeline: Dry-Run sobre BD Docker temporal"]
    D --> E["CI Pipeline: Verificación de ejecución del Rollback (Undo)"]
    E -->|"Validación Exitosa"| F["Pull Request mergeado en main"]
    F --> G["CD Pipeline: Despliegue automatizado a Staging"]
    G --> H["Compuerta de Aprobación Manual (revisión DBA)"]
    H -->|"Aprobado"| I["CD Pipeline: Ejecutar Backup previo a la migración"]
    I --> J["CD Pipeline: Aplicar Migración DDL en Producción"]
    J --> K{"¿Tests de Validación Exitosos?"}
    K -->|"Sí"| L["Despliegue Completado Exitosamente"]
    K -->|"No"| M["Activar Protocolo de Rollback"]
```

### 3.2 Fases del Flujo

#### Fase 3.2.1: Pull Request y Validación Automatizada (CI)
* **SQL Linting:** `sqlfluff` valida el estilo SQL y bloquea patrones inseguros. En particular, las reglas imponen que toda sentencia `CREATE INDEX` debe utilizar siempre la palabra clave `CONCURRENTLY`. Esta regla es crítica en producción: un `CREATE INDEX` convencional (sin `CONCURRENTLY`) adquiere un `AccessExclusiveLock` sobre la tabla destino que bloquea **todas las escrituras** durante la totalidad de la construcción del índice. En tablas grandes de producción, esto puede representar varios minutos de inactividad de la aplicación. El uso de `CONCURRENTLY` construye el índice sin bloquear las escrituras, al costo de un proceso más lento y de mayor duración.
* **Testing Efímero (Dry-Run):** El runner de CI levanta un contenedor Docker de PostgreSQL temporal; Flyway aplica los cambios de esquema.
* **Validación del Rollback:** El runner de CI aplica el script de rollback (Flyway Undo SQL) para confirmar una reversión limpia sin objetos huérfanos.

#### Fase 3.2.2: Despliegue Controlado (CD)
* **Verificación en Staging:** La migración se despliega en Staging y se ejecutan las pruebas de integración de la aplicación.
* **Compuerta de Aprobación Manual:** La compuerta de entorno de GitHub Actions requiere la revisión del DBA antes del despliegue a producción.
* **Punto de Restauración Previo a la Migración:** El pipeline invoca `backup.py` en producción antes de aplicar cualquier DDL.
* **Ejecución del Despliegue:** Flyway aplica la migración en producción; todas las operaciones sobre índices utilizan `CREATE INDEX CONCURRENTLY`.

#### Fase 3.2.3: Protocolo de Rollback
1. **Flyway Undo Rollback:** Ejecutar el archivo de migración undo correspondiente.
2. **Recuperación a un Punto en el Tiempo (PITR):** En caso de corrupción grave de datos, el DBA utiliza el backup previo a la migración más los archivos WAL para restaurar al segundo exacto anterior al despliegue.
