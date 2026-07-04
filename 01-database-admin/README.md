# Sección 1 - Administración de Bases de Datos

Esta sección contiene los detalles de implementación, parámetros de configuración del motor, diseños de esquema, procedimientos de seguridad y scripts de mantenimiento preventivo correspondientes a la Sección 1 de la Evaluación Técnica de DBA.

---

## Índice de Requerimientos y Entregables

| Requerimiento | Tipo | Ubicación del Entregable |
|---------------|------|--------------------------|
| 1. Instalar y configurar PostgreSQL en un host Linux | Código + Documentación | Configuración: [Pasos 1 y 2 a continuación](#punto-1---instalación-y-configuración-de-postgresql) |
| 2. Crear esquema de base de datos (al menos 3 tablas relacionadas) | Código + ERD | Script DDL: [V1__create_schema.sql](./scripts/V1__create_schema.sql) <br> Script de carga de datos: [import_data.sh](./scripts/import_data.sh) <br> Documentación: [Ver Punto 2 a continuación](#punto-2---diseño-del-esquema-y-carga-de-datos) |
| 3. Protocolo de gestión de usuarios y roles | Documentación | Guía: [Ver Punto 3 a continuación](#punto-3---protocolo-de-gestión-de-usuarios-y-roles) |
| 4. Mantenimiento preventivo de la base de datos | Código + Documentación | Script SQL: [maintenance_queries.sql](./scripts/maintenance_queries.sql) <br> Documentación: [Ver Punto 4 a continuación](#punto-4---mantenimiento-preventivo-de-la-base-de-datos) |

---

## Punto 1 - Instalación y Configuración de PostgreSQL

### 1.1 Infraestructura de Servidor (AWS EC2)
Se desplegó una instancia autogestionada de PostgreSQL 16 en AWS:
* Máquina virtual: EC2 t2.micro (1 vCPU, 1 GB de RAM)
* Sistema operativo: Amazon Linux 2023
* Almacenamiento: volumen raíz gp3 de 20 GB
* Red: asociada a una Elastic IP (32.194.43.50) para enrutamiento estable de clientes.

![EC2 Launch Settings](./screenshots/01-ec2-launch-config.png)

![EC2 Disk Volume](./screenshots/02-ec2-storage.png)

![EC2 Elastic IP](./screenshots/04-elastic-ip.png)

![SSH Connection](./screenshots/05-ssh-connected.png)

![PostgreSQL Service Running](./screenshots/06-postgres-service-running.png)

![PostgreSQL Listening](./screenshots/07-postgres-listening.png)

### 1.2 Configuración de Firewall y Seguridad de Red (AWS Security Group)
Se creó un security group `dba-challenge-sg` con los puertos habilitados de forma explícita:
* Puerto 22 (SSH): restringido a la IP del desarrollador para administración por terminal.
* Puerto 5432 (PostgreSQL): habilitado durante la evaluación para la conexión de clientes.
* Puerto 80 (HTTP): abierto para soportar el servidor Percona Monitoring and Management (PMM).

![Security Group Rules](./screenshots/03-security-group-rules.png)

Nota sobre buenas prácticas de seguridad: exponer el puerto 5432 directamente a la Internet pública (0.0.0.0/0) es inseguro. En sistemas productivos, la base de datos debe residir en una subred privada. Los DBAs remotos se conectan mediante un SSH Tunnel (Bastion Host) en el puerto 22 o a través de AWS Client VPN, habilitando únicamente las direcciones IP del gateway seguro.

### 1.3 Configuración y Ajuste del Motor (postgresql.conf)
PostgreSQL fue configurado mediante `/var/lib/pgsql/data/postgresql.conf` con parámetros de memoria optimizados para un sistema de 1 GB de RAM (t2.micro):

```ini
# Connections
listen_addresses = '*'          # Accept connections from all interfaces
max_connections = 100

# Memory Allocations (Tuned for 1 GB total system RAM)
shared_buffers = 256MB          # 25% of RAM allocated for database caching
work_mem = 4MB                  # Per-query sort operations limit
maintenance_work_mem = 64MB     # Dedicated memory for indexes and autovacuum

# Write-Ahead Log (WAL) and Archiving (Required for pgBackRest)
wal_level = replica
archive_mode = on
archive_command = 'cp %p /var/lib/pgsql/wal_archive/%f'

# Logging
log_min_duration_statement = 1000  # Log statements taking more than 1s
log_connections = on
log_disconnections = on
log_line_prefix = '%t [%p]: user=%u,db=%d,app=%a,client=%h '
```

### 1.4 Seguridad de Conexiones (pg_hba.conf)
Las conexiones remotas están restringidas a autenticación por contraseña mediante un mecanismo seguro de desafío-respuesta SASL:
```
# pg_hba.conf rule
host    all             all             0.0.0.0/0               scram-sha-256
```
Este método es más seguro que la autenticación legada `md5` porque previene ataques de repetición (replay attacks) y la interceptación de credenciales. A diferencia de `md5`, el protocolo scram-sha-256 nunca transmite la contraseña en texto plano por la red: en cada autenticación se genera un desafío único (nonce) que invalida cualquier credencial capturada previamente, eliminando así la posibilidad de reutilizarla en conexiones futuras.

![Remote psql Connection](./screenshots/09-remote-psql-connection.png)

![DBeaver New Connection](./screenshots/10-dbeaver-new-connection.png)

![DBeaver Test Connection](./screenshots/14-dbeaver-test-connection.png)

![DBeaver Connected Explorer](./screenshots/15-dbeaver-connected-explorer.png)

---

## Punto 2 - Diseño del Esquema y Carga de Datos

### 2.1 Diseño del Esquema
El esquema modela una base de datos transaccional de comercio electrónico normalizada a 3FN. Contiene 5 tablas relacionadas: `customers`, `products`, `orders`, `order_items` y `payments`.

La definición DDL se encuentra en [V1__create_schema.sql](./scripts/V1__create_schema.sql).

![E-Commerce Entity-Relationship Diagram](./screenshots/01-database-erd.png)

### 2.2 Pipeline ETL Automatizado
La carga de datos está automatizada mediante [import_data.sh](./scripts/import_data.sh).
```bash
# Command to run the ETL import pipeline from your local client machine
./01-database-admin/scripts/import_data.sh
```

---

## Punto 3 - Protocolo de Gestión de Usuarios y Roles

Se implementa una estrategia de roles de grupo para aplicar el principio de mínimo privilegio (PoLP) y evitar la asignación directa de permisos a usuarios individuales.

### 3.1 Definición de Jerarquía de Roles
```sql
-- Create permission group roles (with no login privileges)
CREATE ROLE db_readonly;
CREATE ROLE db_readwrite;

-- Grant schema visibility
GRANT USAGE ON SCHEMA public TO db_readonly, db_readwrite;

-- Read-Only permissions
GRANT SELECT ON ALL TABLES IN SCHEMA public TO db_readonly;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO db_readonly;

-- Read-Write permissions
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO db_readwrite;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO db_readwrite;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO db_readwrite;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO db_readwrite;

-- Create actual user accounts
CREATE USER app_user WITH LOGIN PASSWORD '<APP_USER_PASSWORD_PLACEHOLDER>';
CREATE USER report_user WITH LOGIN PASSWORD '<REPORT_USER_PASSWORD_PLACEHOLDER>';

-- Assign users to their respective permission groups
GRANT db_readwrite TO app_user;
GRANT db_readonly TO report_user;
```

![Users and Roles](./screenshots/08-users-roles.png)

### 3.2 Protocolo de Baja de Empleados (Offboarding)
Cuando un empleado abandona la organización, el acceso a la base de datos debe revocarse sin afectar los esquemas ni eliminar objetos compartidos. Se ejecuta el siguiente procedimiento de DBA:

```sql
-- 1. Identify active sessions for the user and terminate them
SELECT pid FROM pg_stat_activity WHERE usename = 'departed_user';
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE usename = 'departed_user';

-- 2. Lock the account immediately to prevent new logins
ALTER ROLE departed_user NOLOGIN;

-- 3. Reassign ownership of any objects owned by the departed user to db_admin
REASSIGN OWNED BY departed_user TO db_admin;

-- 4. Revoke all explicit permissions and group memberships
DROP OWNED BY departed_user;

-- 5. Drop the user account safely
DROP USER departed_user;
```

---

## Punto 4 - Mantenimiento Preventivo de la Base de Datos

Debido a la arquitectura MVCC de PostgreSQL, las filas modificadas o eliminadas dejan copias obsoletas en el almacenamiento (dead tuples). Esto genera fragmentacion en tablas e índices, desperdiciando espacio y degradando la eficiencia del planificador de consultas.

Los scripts de mantenimiento se encuentran en [maintenance_queries.sql](./scripts/maintenance_queries.sql).

### 4.1 Acciones Clave de Mantenimiento Preventivo
* **VACUUM:** recupera el espacio ocupado por dead tuples y lo marca como disponible para su reutilización. 
* **ANALYZE:** actualiza el catálogo de estadísticas del motor (`pg_statistic`).
* **REINDEX:** los índices fragmentados degradan el rendimiento de las consultas. Reconstruir los índices de forma concurrente (`REINDEX TABLE CONCURRENTLY`) elimina el bloat sin bloquear las operaciones de lectura y escritura en la base de datos. 

### 4.2 Reporte de Tamaño de Tablas en la Base de Datos
```sql
SELECT
    relname AS relation_name,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    pg_size_pretty(pg_total_relation_size(relid) - pg_relation_size(relid)) AS index_size,
    pg_stat_get_live_tuples(relid) AS row_count
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;
```

![Database Relation Sizing Report](./screenshots/16-database-size.png)
