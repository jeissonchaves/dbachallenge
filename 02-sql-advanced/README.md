# Sección 2 - SQL Avanzado y Optimización de Consultas

Esta sección contiene la implementación, los detalles de ejecución y el análisis teórico de los cuatro requerimientos de la Sección 2 de la Evaluación Técnica para DBA.

---

## Índice de Requerimientos y Entregables

| Requerimiento | Tipo | Ubicación del Entregable |
|---|---|---|
| 1. Tres Consultas Avanzadas (Multi-Join, Ventana, Correlacionada) | Código + Explicación | Script: [advanced_queries.sql](./scripts/advanced_queries.sql) <br> Explicación: [Ver Punto 1 más abajo](#punto-1---tres-consultas-sql-avanzadas) |
| 2. Procedimiento Almacenado con Manejo de Errores y Transacciones | Código + Guía | Script: [stored_procedure.sql](./scripts/stored_procedure.sql) <br> Guía: [Ver Punto 2 más abajo](#punto-2---procedimiento-almacenado) |
| 3. Identificar y Optimizar una Consulta Lenta (Planes de Ejecución) | Código + Análisis | Scripts: [slow_query.sql](./scripts/slow_query.sql) y [optimized_query.sql](./scripts/optimized_query.sql) <br> Análisis: [Ver Punto 3 más abajo](#punto-3---optimización-de-consultas-y-análisis-de-explain) |
| 4. Runbook de Degradación de Rendimiento en Producción | Teórico | Guía: [Ver Punto 4 más abajo](#punto-4---runbook-de-degradación-de-rendimiento-en-producción) |

---

## Punto 1 - Tres Consultas SQL Avanzadas

Todos los scripts de consultas se encuentran en [advanced_queries.sql](./scripts/advanced_queries.sql).

### Consulta 1.1: Consulta Multi-Join
Esta consulta une cuatro tablas (orders, customers, order_items y products) para calcular el total de pedidos y los ingresos generados por cada estado del cliente, agrupados por categoría de producto.
* **Propósito:** Permite a los equipos de negocio identificar qué categorías de productos tienen mejor desempeño en regiones geográficas específicas, con el objetivo de optimizar la logística de la cadena de suministro local y la inversión en marketing.

### Consulta 1.2: Consulta con Funciones de Ventana
* **Consulta A (Totales Acumulados):** Calcula las ventas mensuales y utiliza la función de ventana `SUM() OVER (ORDER BY order_month)` para rastrear el crecimiento acumulado de ingresos mes a mes.
  * **Propósito:** Provee a los dashboards ejecutivos trayectorias históricas de ventas e indicadores de crecimiento financiero.
* **Consulta B (DENSE_RANK con CTE):** Agrupa los productos por categoría y utiliza una Expresión de Tabla Común (CTE) `WITH product_category_sales AS (...)` combinada con `DENSE_RANK() OVER (PARTITION BY category ORDER BY revenue DESC)` para asignar posiciones de ranking a los productos según sus ventas totales dentro de cada categoría.
  * **Propósito:** Identifica los productos de mayor rendimiento dentro de cada categoría, manejando productos con ingresos iguales sin omitir posiciones de ranking, mediante una estructura CTE de fácil lectura.

### Consulta 1.3: Consulta con Subconsulta Correlacionada
Esta consulta filtra las líneas de pedido donde el precio unitario es estrictamente superior al precio promedio de todos los productos vendidos pertenecientes a la misma categoría de producto.
* **Propósito:** Detecta compras de artículos premium o de lujo que se desvían del precio estándar, lo cual es útil para la gestión de catálogos, segmentación de marketing y detección de anomalías.

---

## Punto 2 - Procedimiento Almacenado

El script DDL de procedimientos se encuentra en [stored_procedure.sql](./scripts/stored_procedure.sql).

### Detalles del Procedimiento: `sp_generate_monthly_sales_summary`
* **Entradas:** `p_year INT`, `p_month INT`
* **Salidas:** `p_total_sales NUMERIC`, `p_processed_orders INT`
* **Creación Automática de Tabla:** Verifica la existencia de la tabla `monthly_sales_summary` y la crea en tiempo de ejecución si no existe.
* **Manejo de Errores y Atomicidad:** Utiliza un bloque PL/pgSQL con `EXCEPTION WHEN OTHERS`. Al ingresar al bloque de excepción se crea una subtransacción (savepoint) que revierte automáticamente todos los cambios realizados dentro del procedimiento si ocurre un error, evitando así la persistencia de métricas históricas incompletas.

### Guía de Compilación y Ejecución

```sql
-- 1. Llamar al procedimiento con parámetros de marcador de posición para los argumentos OUT
CALL public.sp_generate_monthly_sales_summary(2018, 3, NULL, NULL);

-- 2. Verificar que la tabla de estadísticas fue poblada correctamente
SELECT * FROM monthly_sales_summary;
```

---

## Punto 3 - Optimización de Consultas y Análisis de Explain

Archivo de consulta lenta objetivo: [slow_query.sql](./scripts/slow_query.sql)  
Archivo de consulta optimizada objetivo (con sentencias de creación de índices): [optimized_query.sql](./scripts/optimized_query.sql)

### Escenario Objetivo
La aplicación realiza una búsqueda sobre pedidos que coincidan con una ubicación de cliente específica (estado 'SP'), un estado de pedido 'delivered' y un rango de tiempo de compra acotado (del 1 de enero de 2018 al 1 de abril de 2018).

### 3.1 Plan de Ejecución Antes de la Optimización (Sequential Scans)

* **Cuello de Botella:** Sequential scan sobre `orders` (filtrando 78.814 filas) y sobre `customers` (filtrando 55.801 filas). Tiempo de ejecución: 122,51 ms.

![DBeaver Explain Plan Before Optimization](./screenshots/01-explain-before.png)

![DBeaver Query Execution Output Before Optimization](./screenshots/02-execution-before.png)

### 3.2 Índices Aplicados

```sql
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_purchase_timestamp ON orders(order_purchase_timestamp);
CREATE INDEX idx_customers_state ON customers(customer_state);
```

### 3.3 Plan de Ejecución Después de la Optimización (Bitmap Index Scans)


### Resumen de Rendimiento
* El tiempo de ejecución se redujo a 112,78 ms.
* El optimizador cambió de lecturas secuenciales a Bitmap Index Scans.
* Bajo cargas de trabajo concurrentes, esto previene la saturación de CPU y elimina la presión de lecturas aleatorias en disco.

![DBeaver Explain Plan After Optimization](./screenshots/03-explain-after.png)

![DBeaver Query Execution Output After Optimization](./screenshots/04-execution-after.png)

---

## Punto 4 - Runbook de Degradación de Rendimiento en Producción

### 4.1 Paso 1: Triaje de Infraestructura (Nivel de Host)
* **CPU y Memoria:** Ejecutar `top` o `htop`. Monitorear el promedio de carga del sistema a 1, 5 y 15 minutos. Un uso elevado de swap indica agotamiento de la RAM física.
* **Saturación de I/O en Disco:** Ejecutar `iostat -xz 1` o `iotop`. Revisar la columna `%util`. Valores cercanos al 100% indican saturación del disco.
* **Tráfico de Red:** Ejecutar `sar -n DEV 1` para verificar la capacidad de conexión.

### 4.2 Paso 2: Diagnóstico de Consultas en Tiempo Real (Nivel de Base de Datos)

#### Identificar Consultas Activas con más de 5 segundos de ejecución
```sql
SELECT 
    pid,
    now() - query_start AS duration,
    state,
    query,
    client_addr
FROM pg_stat_activity
WHERE state != 'idle'
  AND (now() - query_start) > INTERVAL '5 seconds'
ORDER BY duration DESC;
```

#### Identificar Conexiones Bloqueantes (Contención de Locks)
```sql
SELECT
    blocking.pid AS blocking_pid,
    blocking.query AS blocking_query,
    blocked.pid AS blocked_pid,
    blocked.query AS blocked_query,
    age(clock_timestamp(), blocked.query_start) AS blocked_duration
FROM pg_stat_activity blocked
JOIN pg_stat_activity blocking
    ON blocking.pid = ANY(pg_blocking_pids(blocked.pid))
WHERE cardinality(pg_blocking_pids(blocked.pid)) > 0
ORDER BY blocked_duration DESC;
```

### 4.3 Paso 3: Análisis Histórico de Consultas Lentas
```sql
SELECT 
    query,
    calls,
    total_exec_time / 1000 AS total_seconds,
    (total_exec_time / calls) AS avg_ms,
    rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 5;
```

### 4.4 Paso 4: Protocolo de Coordinación y Mitigación
1. **Mitigación Inmediata:** Si una sola consulta está bloqueando el tráfico de producción, cancelarla de forma controlada con `SELECT pg_cancel_backend(pid);`. Si no responde en 30 segundos, terminarla con `SELECT pg_terminate_backend(pid);`.
2. **Análisis en Aislamiento:** Extraer la consulta lenta y ejecutar `EXPLAIN (ANALYZE, BUFFERS)` en el entorno de Staging (no ejecutar EXPLAIN ANALYZE sobre consultas de escritura en producción).
3. **Resolución No Disruptiva:** Si el cuello de botella requiere un nuevo índice, crearlo usando:
   ```sql
   CREATE INDEX CONCURRENTLY idx_name ON table_name(column_name);
   ```
