# Runbook — Agotamiento y Perdida Masiva de Conexiones (P1)

Este manual describe las acciones inmediatas y correctivas ante un escenario de saturacion de conexiones en el servidor PostgreSQL, el cual impide el acceso de nuevos hilos de la aplicacion y bloquea la ejecucion de transacciones.

---

## 1. Metadatos del Runbook

- **Severidad:** P1 - Critico (Degradacion Mayor / Bloqueo Total)
- **Tiempo de Respuesta Objetivo (TTA):** < 15 minutos
- **Tiempo de Resolucion Objetivo (TTR):** < 2 horas
- **Responsable:** DBA On-Call

---

## 2. Sintomas de Activacion

- Alertas en PMM/Grafana: `Active Connection Count > 90% of max_connections`.
- Los logs de aplicacion reportan el error: `FATAL: sorry, too many clients already`.
- El frontend web experimenta timeouts en peticiones CRUD basicas.

---

## 3. Diagnostico Inmediato (Base de Datos)

El DBA debe conectarse localmente por terminal o via un tunel SSH estable para ejecutar los siguientes diagnosticos en la consola de PostgreSQL:

```sql
-- 1. Contar conexiones totales por estado y usuario
SELECT 
    state, 
    usename, 
    application_name, 
    client_addr, 
    count(*) AS connection_count
FROM pg_stat_activity
GROUP BY state, usename, application_name, client_addr
ORDER BY connection_count DESC;

-- 2. Identificar conexiones inactivas (idle) en transacciones abiertas de larga duracion
-- Estas conexiones bloquean recursos sin liberar locks.
SELECT 
    pid, 
    usename, 
    application_name, 
    client_addr, 
    state, 
    age(clock_timestamp(), query_start) AS query_duration,
    age(clock_timestamp(), state_change) AS idle_duration,
    query
FROM pg_stat_activity
WHERE state = 'idle in transaction'
ORDER BY idle_duration DESC
LIMIT 10;
```

---

## 4. Procedimiento de Intervencion Inmediata

Siga estos pasos de manera jerarquica para restaurar el acceso al pool de conexiones:

### Paso 1: Cancelar conexiones ociosas (Idle) de forma selectiva
Termine las sesiones de usuarios de reporte u operaciones no criticas que hayan estado inactivas por mas de 10 minutos para liberar slots inmediatamente:

```sql
SELECT 
    pid, 
    usename, 
    pg_terminate_backend(pid) AS terminated,
    query
FROM pg_stat_activity
WHERE state = 'idle'
  AND state_change < now() - INTERVAL '10 minutes'
  AND usename <> 'postgres' -- Excluir usuario administrador principal
  AND backend_type = 'client backend';
```

### Paso 2: Throttling temporal de conexiones no criticas (Opcional)
Si las conexiones siguen saturadas por hilos de reportes u operaciones analiticas en segundo plano, puede revocar temporalmente el permiso de conexion (`CONNECT`) al rol correspondiente para dar prioridad a la aplicacion principal de compras:

```sql
ALTER ROLE report_user NOLOGIN;
-- O alternativamente, revocar privilegios de conexion a la base de datos
REVOKE CONNECT ON DATABASE ecommerce FROM db_readonly;

-- Terminar las conexiones activas del rol bloqueado para liberar slots de inmediato
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE usename = 'report_user';
```

### Paso 3: Incrementar temporalmente max_connections (Ultimo recurso)
**ADVERTENCIA:** Aumentar `max_connections` en un host con pocos recursos (t2.micro con 1 GB RAM) puede llevar a la caida del servidor por falta de memoria (OOM). Solo haga esto si tiene certeza de que el consumo de memoria por conexion (`work_mem`) esta bajo control y cuenta con swaps de memoria virtual activos.

1. Edite `/var/lib/pgsql/data/postgresql.conf`:
   ```ini
   max_connections = 150  # Incrementar con moderacion
   ```
2. Este parametro es estatico y requiere reiniciar el motor:
   ```bash
   sudo systemctl restart postgresql
   ```

---

## 5. Solucion de Arquitectura Definitiva (PgBouncer)

Para evitar la saturacion recurrente de conexiones debido al overhead de hilos de conexion persistentes de la aplicacion, se debe implementar **PgBouncer** como pooler de conexiones intermedio.

### 5.1 Configuracion en Modo Transaccion (`transaction mode`)
Configure `pgbouncer.ini` con los siguientes parametros optimizados para el e-commerce:

```ini
[databases]
ecommerce = host=127.0.0.1 port=5432 dbname=ecommerce

[pgbouncer]
logfile = /var/log/pgbouncer.log
pidfile = /var/run/pgbouncer.pid
listen_addr = *
listen_port = 6432
auth_type = scram-sha-256
auth_file = /etc/pgbouncer/userlist.txt
pool_mode = transaction  # El pooler libera el slot de BD tan pronto termina la transaccion
max_client_conn = 1000   # Permite recibir hasta 1000 clientes concurrentes
default_pool_size = 30   # Mantiene maximo 30 conexiones reales abiertas a PostgreSQL
```

---

## 6. Verificacion de Salud

Confirme que las conexiones activas retornaron a niveles saludables (< 70% de la capacidad maxima del motor):

```sql
SELECT 
    count(*) AS current_connections,
    (SELECT setting::int FROM pg_settings WHERE name = 'max_connections') AS max_allowed,
    round((count(*)::float / (SELECT setting::float FROM pg_settings WHERE name = 'max_connections')) * 100) AS utilization_percentage
FROM pg_stat_activity;
```
