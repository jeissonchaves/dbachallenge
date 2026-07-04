# Runbook — Corrupcion de Datos en Base de Datos (P1)

Este manual tecnico detalla el procedimiento para identificar y mitigar anomalias de corrupcion fisica o logica en archivos de datos de PostgreSQL 16, minimizando la perdida de informacion y restaurando la consistencia transaccional.

---

## 1. Metadatos del Runbook

- **Severidad:** P1 - Critico (Complejidad Alta)
- **Tiempo de Respuesta Objetivo (TTA):** < 15 minutos
- **Tiempo de Resolucion Objetivo (TTR):** Depende del tamano de la base de datos (Restauracion PITR)
- **Responsable:** DBA Senior / Lead DBA

---

## 2. Sintomas de Activacion

- Errores de lectura en los logs del motor: `ERROR: invalid page header in block X of relation Y`.
- Falla al realizar backups fisicos o logicos: `pg_dump` aborta con error de lectura en paginas de datos.
- Bloques corruptos identificados por `autovacuum` o chequeo de checksums.
- Inconsistencia logica: violaciones de integridad referencial (e.g. llaves foraneas que apuntan a registros inexistentes).

---

## 3. Flujo de Diagnostico

El DBA debe seguir los siguientes pasos para evaluar el alcance de la corrupcion:

```mermaid
graph TD
    A["Falla de Consistencia de Datos"] --> B["1. Inspeccionar logs de PostgreSQL"]
    B --> C{"¿Error es fisico o logico?"}
    
    C -->|"Fisico: Block/Page Error"| D["2. Identificar relacion afectada"]
    C -->|"Logico: Constraint/FK Error"| E["3. Identificar registros inconsistentes"]
    
    D --> F["Proceder con PITR o Reparacion con pg_filedump"]
    E --> G["Corregir via Script SQL controlado"]
```

### 3.1 Identificar el objeto afectado mediante consulta SQL
Si los logs del sistema reportan corrupcion en un bloque de disco o ID de archivo especifico, convierta el OID de la relacion a un nombre de tabla legible:

```sql
-- Convertir OID o Relfilenode a nombre de tabla fisico
SELECT 
    pg_class.relname AS table_name,
    pg_namespace.nspname AS schema_name
FROM pg_class
JOIN pg_namespace ON pg_class.relnamespace = pg_namespace.oid
WHERE pg_class.relfilenode = 16405; -- Reemplace con el numero de relfilenode del log
```

### 3.2 Verificar integridad del cluster mediante pg_dump
Ejecute un test de lectura completa de la base de datos a nivel de aplicacion:

```bash
# Ejecutar un pg_dump nulo para forzar la lectura secuencial de todas las paginas
pg_dump -h localhost -U db_admin -d ecommerce -f /dev/null
# Si finaliza sin errores, no hay corrupcion fisica activa en los datos principales
```

---

## 4. Procedimientos de Recuperacion

### Escenario A: Corrupcion Fisica (Falla en Bloque / Pagina)

Si PostgreSQL reporta `invalid page header` o fallas similares de lectura de bloque debido a problemas de hardware o cortes electricos repentinos:

#### Paso 1: Intentar recuperacion en caliente del bloque (si es un indice)
Si la corrupcion fisica ocurre en un indice (y no en la tabla base/heap), la solucion es rapida y de bajo impacto:

```sql
-- Reconstruir el indice corrupto de forma concurrente
REINDEX INDEX CONCURRENTLY idx_orders_purchase_timestamp;
-- Si falla por bloqueo del indice corrupto, eliminelo e indexe de nuevo
```

#### Paso 2: Point-in-Time Recovery (PITR) a un estado sano (Recomendado)
Si la corrupcion se encuentra en las paginas de datos de las tablas (`heap`), el camino mas seguro y consistente para evitar perdida de integridad referencial es realizar un PITR a un momento anterior a la ocurrencia del error:

1. Detenga el motor:
   ```bash
   sudo systemctl stop postgresql
   ```
2. Mueva el directorio de datos actual a una ruta de respaldo (no borre nada):
   ```bash
   sudo mv /var/lib/pgsql/data /var/lib/pgsql/data_corrupto
   ```
3. Restaure el ultimo backup base fisico.
4. Configure el archivo `/var/lib/pgsql/data/postgresql.auto.conf` o `recovery.signal` con el punto en el tiempo destino (previo al primer registro de error en el log):
   ```ini
   restore_command = 'cp /var/lib/pgsql/wal_archive/%f %p'
   recovery_target_time = '2026-07-05 03:30:00 UTC'
   ```
5. Inicie PostgreSQL para aplicar los WAL archivados:
   ```bash
   sudo systemctl start postgresql
   ```

---

### Escenario B: Corrupcion Logica (Violacion de Constraints)

Si la base de datos es consistente a nivel fisico, pero se detectan datos huerfanos debido a scripts directos ejecutados de forma manual sin checks activos:

1. Identifique los registros huerfanos:
   ```sql
   SELECT count(*) 
   FROM order_items 
   WHERE order_id NOT IN (SELECT order_id FROM orders);
   ```
2. Ejecute un script de resolucion controlado en una transaccion explicita para corregir o purgar la inconsistencia:
   ```sql
   BEGIN;
   -- Insertar registros dummy para preservar integridad historica
   INSERT INTO orders (order_id, customer_id, order_status)
   SELECT DISTINCT order_id, 'dummy_customer', 'delivered'
   FROM order_items
   WHERE order_id NOT IN (SELECT order_id FROM orders);
   COMMIT;
   ```

---

## 5. Medidas de Prevencion y Monitoreo

1. **Data Checksums habilitados:** Todo cluster de base de datos en produccion debe inicializarse con checksums habilitados (`initdb --data-checksums`). Esto permite detectar corrupcion de bloques en el instante en que se lee el archivo de disco, antes de que el error se propague a la memoria RAM.
   * *Verificar si esta activo:*
     ```sql
     SHOW data_checksums;
     ```
2. **Backups periodicos probados:** Siga el plan de validacion semanal detallado en la Seccion 3 en una instancia sandbox aislada.
