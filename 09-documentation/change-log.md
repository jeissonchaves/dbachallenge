# Registro de Cambios (Change Log)

Este documento registra de forma cronológica todas las modificaciones estructurales (DDL), cambios de configuración paramétrica y gestión de usuarios aplicados en las bases de datos del entorno del proyecto.

---

## [1.0.0] — 2026-07-04

### Sección 1: Administración y Configuración Base
- **Creado:** Script de migración inicial `01-database-admin/scripts/V1__create_schema.sql` con el diseño en 3NF de las tablas `customers`, `products`, `orders`, `order_items` y `payments`.
- **Configurado:** Parámetros de rendimiento de memoria optimizados para 1 GB RAM en `/var/lib/pgsql/data/postgresql.conf` (`shared_buffers = 256MB`, `work_mem = 4MB`).
- **Creado:** Roles de seguridad `db_readonly` y `db_readwrite` en el servidor EC2 de desarrollo.

### Sección 2: Optimización y SQL Avanzado
- **Creado:** Procedimiento almacenado `sp_generate_monthly_sales_summary` con control transaccional robusto y manejo de excepciones.
- **Creado:** Índices de rendimiento para llaves foráneas y filtros en la tabla `orders` (`idx_orders_customer_id`, `idx_orders_purchase_timestamp`) y `customers` (`idx_customers_state`).

### Sección 3: Backup y Recuperación
- **Creado:** Script de automatización en Python `backup.py` para respaldos físicos base semanales y sincronización de logs WAL.
- **Creado:** Script de restauración automatizada `restore_pitr.sh` para Point-in-Time Recovery.
- **Configurado:** Modo de archivado continuo de WAL y comando `archive_command` en `postgresql.conf`.

### Sección 4: Monitoreo
- **Creado:** Stack Docker Compose local conteniendo PMM Server y el túnel Cloudflare para visibilidad externa.
- **Configurado:** Registro de la instancia EC2 remota en el inventario PMM a través de un túnel SSH reverso en el puerto `8443`.
- **Configurado:** Reglas de alerta del Grafana Alertmanager integradas a Slack para notificar conexiones y bloqueos activos.

### Sección 5: Automatización
- **Creado:** Script Python `dba_toolkit.py` programado en el crontab del usuario `postgres` para ejecutar análisis semanales de integridad de índices, espacio y uso.

### Sección 6: Seguridad y Auditoría
- **Creado:** Script en Bash `generate_certs.sh` para crear una autoridad certificadora (CA) propia y certs de servidor.
- **Configurado:** Parámetros `ssl = on` en `postgresql.conf` y restricción de red remota a conexiones cifradas `hostssl` en `pg_hba.conf` forzando cifrado TLS v1.3.
- **Creado:** Políticas de seguridad a nivel de fila (Row-Level Security) en la tabla `customers` para restringir accesos analíticos regionales.
- **Creado:** Vista de enmascaramiento dinámico `v_payments` para ocultar números de tarjetas de crédito.
- **Instalado:** Compilación desde fuentes e instalación de la extensión **pgAudit** para auditoría forense DDL y de modificaciones.

### Sección 8: Base de Datos en la Nube
- **Creado:** Plantilla de Terraform en `/terraform` conteniendo la definición de red completa (VPC, Subnets, Subnet Group, Security Group) y la instancia AWS RDS PostgreSQL 16 con cifrado en reposo KMS activado.
- **Configurado:** Parameter Group customizado en RDS forzando SSL en tránsito mediante el parámetro `rds.force_ssl = 1`.
- **Creado:** Secreto en AWS Secrets Manager para el control automatizado y seguro de las credenciales de la RDS.
- **Creado:** Script en Bash `ec2_to_rds_migration.sh` para automatizar la migración con validación de datos cruzados.
