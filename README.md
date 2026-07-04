# Prueba Tecnica DBA - Lite Thinking
## Database Administrator Technical Assessment 2026

---

## Convencion de Idiomas

Todos los **documentos de respuesta, manuales y guias** (archivos README.md y archivos .md) estan escritos en **espanol**, respondiendo directamente a cada pregunta del enunciado de la prueba.

Todo el **codigo fuente** (scripts SQL, Python, Bash, archivos de configuracion .ini/.conf, y comentarios dentro del codigo) se documenta en **ingles**, siguiendo el estandar de la industria para proyectos de software y bases de datos.

---

## Estructura del Proyecto

Cada punto de la prueba se desarrolla dentro de su propio directorio con un README independiente que contiene la respuesta completa al requerimiento. El evaluador puede navegar directamente al directorio de cada seccion para revisar la implementacion, los scripts y la evidencia fotografica.

```
dbachallenge/
├── README.md                        <- Este archivo (indice general)
├── 01-database-admin/               <- Punto 1: Administracion y configuracion
├── 02-sql-advanced/                 <- Punto 2: SQL avanzado y optimizacion
├── 03-backup-recovery/              <- Punto 3: Backup, recuperacion y HA
├── 04-monitoring/                   <- Punto 4: Monitoreo y observabilidad
├── 05-automation/                   <- Punto 5: Automatizacion y scripting
├── 06-security/                     <- Punto 6: Seguridad y auditoria
├── 07-incident-management/          <- Punto 7: Soporte 24/7 e incidencias
├── 08-cloud/                        <- Punto 8: Base de datos en la nube
├── 09-documentation/                <- Punto 9: Documentacion y mejora continua
└── terraform/                       <- Infraestructura como codigo (IaC)
```

---

## Indice de Secciones

| # | Seccion | Directorio | Descripcion |
|---|---------|-----------|-------------|
| 1 | Administracion de BD | [01-database-admin/](./01-database-admin/README.md) | Instalacion y configuracion de PostgreSQL 16 en EC2, diseno del esquema de datos e-commerce, gestion de roles y usuarios, y mantenimiento preventivo |
| 2 | SQL Avanzado y Optimizacion | [02-sql-advanced/](./02-sql-advanced/README.md) | Consultas avanzadas (multi-join, funciones de ventana, subconsultas correlacionadas), procedimiento almacenado con manejo de errores, optimizacion con EXPLAIN ANALYZE, y runbook de degradacion de rendimiento |
| 3 | Backup, Recovery y HA | [03-backup-recovery/](./03-backup-recovery/README.md) | Estrategia de backups fisicos con pg_basebackup, simulacion de desastre y recuperacion PITR, estrategia de validacion de backups y arquitecturas de Alta Disponibilidad con Streaming Replication |
| 4 | Monitoreo y Observabilidad | [04-monitoring/](./04-monitoring/README.md) | Configuracion de PMM (Percona Monitoring and Management) via Docker, catalogo de 7 metricas clave, integracion de alertas Slack, herramientas de diagnostico forensico y arquitectura de auto-remediacion ante picos de carga |
| 5 | Automatizacion y Scripting | [05-automation/](./05-automation/README.md) | Script Python DBA Toolkit (verificacion de integridad, tamanos de tablas, indices no utilizados), programacion via cron con logging, y pipeline CI/CD para migraciones de esquema con Flyway y GitHub Actions |
| 6 | Seguridad y Auditoria | [06-security/](./06-security/README.md) | Cifrado SSL/TLS v1.3, separacion de roles con minimo privilegio, Row-Level Security (RLS), enmascaramiento dinamico de datos, auditoria con pgAudit y gestion de vulnerabilidades CVE |
| 7 | Soporte 24/7 e Incidencias | [07-incident-management/](./07-incident-management/README.md) | Runbooks de incidentes criticos (BD inaccesible, deadlocks, disco critico, consultas bloqueantes), plantilla ITIL de postmortem y matriz de escalacion por severidad |
| 8 | Base de Datos en la Nube | [08-cloud/](./08-cloud/README.md) | Configuracion de AWS RDS PostgreSQL, migracion EC2 a RDS, comparativa EC2 self-managed vs RDS managed, y estrategia de seguridad en entornos hibridos |
| 9 | Documentacion | [09-documentation/](./09-documentation/README.md) | Diagramas de arquitectura AWS, ADRs (Architecture Decision Records), runbooks operacionales diarios/semanales/mensuales y guia de onboarding para nuevos DBAs |
| - | Infraestructura (Terraform) | [terraform/](./terraform/README.md) | Provisionamiento completo del stack AWS (VPC, EC2, RDS, S3, IAM, CloudWatch) como codigo reutilizable y reproducible |

---

## Stack Tecnologico

| Capa | Herramienta | Version |
|------|-------------|---------|
| Motor de BD principal | PostgreSQL | 16.14 en EC2 Amazon Linux 2023 |
| BD administrada en nube | AWS RDS PostgreSQL | 16 (db.t3.micro) |
| Backup fisico | pg_basebackup + WAL Archiving | Nativo PostgreSQL 16 |
| Monitoreo | Percona Monitoring and Management (PMM) | 2.x via Docker |
| Auditoria | pgAudit | REL_16_STABLE (compilado desde fuente) |
| Automatizacion | Python 3 + psycopg2 + Bash | Python 3.9+ |
| Migraciones CI/CD | Flyway + GitHub Actions | - |
| Seguridad BD | pgAudit + SSL/TLS + AWS Secrets Manager | - |
| Tunelizacion publica | Cloudflare Tunnel (cloudflared) | Ultima version |
| Infraestructura como codigo | Terraform | >= 1.7 |

---

## Infraestructura Desplegada

La prueba utiliza una instancia EC2 propia con PostgreSQL 16 instalado y configurado manualmente como base de datos principal para todas las secciones practicas (1-7). Para la seccion 8 se utiliza adicionalmente AWS RDS.

| Componente | Valor |
|-----------|-------|
| Proveedor | AWS (Free Tier) |
| Instancia EC2 | t2.micro - 1 vCPU, 1 GB RAM |
| Sistema Operativo | Amazon Linux 2023 |
| Almacenamiento | 20 GB gp3 |
| IP Elastica (fija) | 32.194.43.50 |
| Puerto PostgreSQL | 5432 |
| Base de datos | ecommerce |

---

## Guia de Conexion para el Evaluador

### Conexion a la Base de Datos (EC2 - PostgreSQL)

**Desde DBeaver, psql u otro cliente compatible:**

| Parametro | Valor |
|-----------|-------|
| Host | `32.194.43.50` |
| Puerto | `5432` |
| Base de datos | `ecommerce` |
| Usuario administrador | `db_admin` |
| Contrasena | `<CONTRASENA_ENVIADA_POR_CORREO>` |
| SSL Mode | `require` (conexion cifrada TLS v1.3) |

```bash
# Conexion via psql desde terminal
PGPASSWORD=<CONTRASENA_ENVIADA_POR_CORREO> psql -h 32.194.43.50 -p 5432 -U db_admin -d ecommerce
```

**Usuarios adicionales creados durante la prueba (para verificar RLS y enmascaramiento):**

| Usuario | Contrasena | Rol asignado | Proposito |
|---------|-----------|-------------|----------|
| `analyst_user` | `<ANALYST_PASSWORD_ENVIADA_POR_CORREO>` | `db_readonly` | Verificar Row-Level Security en tabla `customers` |
| `app_user` | `<APP_PASSWORD_ENVIADA_POR_CORREO>` | `db_readwrite` | Verificar permisos de lectura/escritura |

### Acceso al Panel de Monitoreo PMM

El servidor PMM corre localmente via Docker y se expone publicamente mediante un tunel Cloudflare. El tunel genera una URL nueva cada vez que se inicia el stack de monitoreo.

**Para obtener la URL de acceso publico al PMM:**

```bash
# Paso 1: Iniciar el stack de monitoreo (ejecutar en la maquina local del candidato)
cd dbachallenge/04-monitoring/
docker-compose up -d

# Paso 2: Obtener la URL publica del tunel
docker logs pmm-tunnel 2>&1 | grep -o -E 'https://[a-zA-Z0-9-]*\.trycloudflare\.com' | head -n 1
```

**Credenciales del panel PMM:**

| Parametro | Valor |
|-----------|-------|
| URL | URL del tunel (ver comando anterior) |
| Usuario | `admin` |
| Contrasena | `admin` |

---

## Dataset - E-Commerce (Kaggle)

El dataset real de e-commerce brasileno con aproximadamente 99 mil ordenes fue cargado y utilizado como base de datos de trabajo para todos los ejercicios practicos.

| Tabla | Filas aprox. | Descripcion |
|-------|-------------|-------------|
| `customers` | 99,441 | Clientes con ubicacion (ciudad, estado, codigo postal) |
| `orders` | 99,441 | Ordenes con marcas de tiempo y estado de entrega |
| `order_items` | 112,650 | Lineas de orden: producto, vendedor, precio unitario |
| `products` | 32,951 | Catalogo con categoria y dimensiones fisicas |
| `payments` | 103,886 | Pagos: tipo (tarjeta, voucher, etc.), cuotas y monto |

**Consultas de verificacion del dataset:**

```sql
-- Conteo general de registros por tabla
SELECT 'customers'  AS tabla, COUNT(*) AS registros FROM customers
UNION ALL
SELECT 'orders',      COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'products',    COUNT(*) FROM products
UNION ALL
SELECT 'payments',    COUNT(*) FROM payments;

-- Tamano de la base de datos
SELECT pg_size_pretty(pg_database_size('ecommerce')) AS tamano_total;
```

---

## Consultas de Verificacion por Seccion

El evaluador puede ejecutar las siguientes consultas en la base de datos para verificar las implementaciones clave de cada seccion:

### Seccion 1 - Administracion
```sql
-- Verificar roles y usuarios creados
SELECT rolname, rolcanlogin, rolsuper FROM pg_roles WHERE rolname IN ('db_readonly','db_readwrite','db_admin','analyst_user','app_user') ORDER BY rolname;
```

### Seccion 2 - SQL Avanzado
```sql
-- Verificar el procedimiento almacenado
CALL public.sp_generate_monthly_sales_summary(2018, 1, NULL, NULL);
SELECT * FROM monthly_sales_summary ORDER BY year, month;
```

### Seccion 3 - Backup
```sql
-- Verificar configuracion de WAL archiving
SHOW wal_level;
SHOW archive_mode;
SHOW archive_command;
```

### Seccion 4 - Monitoreo
```sql
-- Verificar extensiones de monitoreo activas
SELECT name, installed_version FROM pg_available_extensions WHERE name IN ('pg_stat_statements','pgaudit') AND installed_version IS NOT NULL;

-- Consultas mas lentas (top 5)
SELECT query, calls, ROUND((total_exec_time/calls)::numeric, 2) AS avg_ms
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 5;
```

### Seccion 5 - Automatizacion
```sql
-- Verificar indices no utilizados (toolkit result)
SELECT relname AS tabla, indexrelname AS indice, idx_scan
FROM pg_stat_user_indexes
WHERE idx_scan = 0
  AND indexrelname NOT IN (SELECT conname FROM pg_constraint WHERE contype IN ('p','u'))
ORDER BY relname;
```

### Seccion 6 - Seguridad
```sql
-- Verificar SSL activo
SHOW ssl;
SELECT pid, ssl, version, cipher, bits FROM pg_stat_ssl WHERE pid = pg_backend_pid();

-- Verificar RLS en tabla customers
SELECT tablename, rowsecurity FROM pg_tables WHERE tablename = 'customers';

-- Verificar enmascaramiento (conectarse como analyst_user)
SELECT payment_type, card_number FROM v_payments WHERE card_number IS NOT NULL LIMIT 5;

-- Verificar pgAudit instalado
SELECT * FROM pg_extension WHERE extname = 'pgaudit';
```
