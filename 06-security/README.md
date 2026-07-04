# Sección 6 - Seguridad y Auditoría

Esta sección contiene las guías de implementación, scripts de configuración y logs forenses de auditoría correspondientes al Punto 6 de la Evaluación Técnica de DBA.

---

## Índice de Requisitos y Entregables

| Requisito | Tipo | Ubicación del Entregable |
|-----------|------|--------------------------|
| 1. Hardening: SSL, Roles, RLS y Enmascaramiento | Configuración + Guía | Guía: [security_hardening_guide.md](./security_hardening_guide.md) <br> Script DDL de roles: [create_roles_rls_masking.sql](./scripts/create_roles_rls_masking.sql) |
| 2. Extensión pgAudit y Consultas Forenses | Script + Guía | Consultas SQL: [audit_forensic_queries.sql](./scripts/audit_forensic_queries.sql) <br> Config: [Ver Punto 2 a continuación](#punto-2---logging-de-auditoría-pgaudit) |
| 3. Marco de Gestión de Vulnerabilidades | Metodología | Marco de Vulnerabilidades: [Ver Punto 3 a continuación](#punto-3---gestión-de-vulnerabilidades-en-producción) |

---

## Punto 2 - Logging de Auditoría (pgAudit)

Para registrar cambios DDL administrativos, modificaciones en la membresía de roles y escrituras en tablas sensibles, la extensión pgAudit fue compilada e instalada en la instancia EC2 de base de datos.

### 2.1 Compilación e Instalación de pgAudit
Dado que el paquete no estaba disponible en los repositorios DNF estándar de AL2023, fue compilado desde el código fuente utilizando la librería de desarrollo de PostgreSQL 16:

```bash
# 1. Instalar herramientas de compilación y el paquete de desarrollo de PostgreSQL 16
sudo dnf install -y postgresql16-server-devel clang make gcc git

# 2. Clonar el código fuente de pgAudit y hacer checkout de la rama estable de PostgreSQL 16
git clone https://github.com/pgaudit/pgaudit.git /tmp/pgaudit
cd /tmp/pgaudit
git checkout REL_16_STABLE

# 3. Compilar e instalar
make USE_PGXS=1
sudo USE_PGXS=1 make install
```

### 2.2 Configuración del Servidor (`postgresql.conf`)

```ini
shared_preload_libraries = 'pgaudit, pg_stat_statements'
pgaudit.log = 'ddl, role, write'
pgaudit.log_catalog = off
pgaudit.log_relation = on
pgaudit.log_parameter = on
```

```sql
CREATE EXTENSION IF NOT EXISTS pgaudit;
```

### 2.3 Verificación del Registro de Auditoría

```bash
sudo grep -a "AUDIT:" /var/lib/pgsql/data/log/postgresql-Sat.log
```

```
2026-07-04 12:48:40 UTC [187418]: user=postgres,db=ecommerce LOG: AUDIT: SESSION,1,1,DDL,CREATE TABLE,TABLE,public.test_audit_table,...
```

![Salida de verificación del log DDL de pgAudit](./screenshots/04-pgaudit-ddl-verification-log.png)

### 2.4 Configuración de Consultas Forenses de Incidentes
Consulte [audit_forensic_queries.sql](./scripts/audit_forensic_queries.sql) para las instrucciones SQL que permiten:
1. Crear la tabla `postgres_log` para importar logs en formato CSV.
2. Ejecutar consultas SQL forenses para investigar intentos de fuerza bruta, DDL no autorizado y modificaciones en tablas sensibles.

---

## Punto 3 - Gestión de Vulnerabilidades en Producción

### 3.1 Fases del Flujo

```mermaid
graph TD
    A["Vulnerabilidad Reportada (CVE)"] --> B["Evaluación y Análisis de Impacto"]
    B --> C{"¿La configuración en ejecución es vulnerable?"}
    C -->|"No"| D["Registrar falso positivo y continuar monitoreo"]
    C -->|"Sí"| E["Aplicar Controles Compensatorios Inmediatos"]
    E --> F["Probar el Parche en Entorno de Staging"]
    F --> G["Programar Ventana de Mantenimiento"]
    G --> H["Aplicar Parche en Producción"]
    H --> I["Verificación Post-Parche y Monitoreo"]
```

### 3.2 Detalles del Flujo

#### Fase 3.2.1: Evaluación y Análisis de Impacto
* **Evaluación del Score CVSS:** Las vulnerabilidades críticas (puntuación 9.0-10.0) requieren mitigación inmediata dentro de las 24-48 horas.
* **Identificación del Alcance:** Verificar si la versión de PostgreSQL en ejecución (16.14) y sus configuraciones se encuentran afectadas.

#### Fase 3.2.2: Controles Compensatorios Inmediatos
* **Aislamiento de Red:** Bloquear el puerto 5432 a nivel del AWS Security Group.
* **Refuerzo de Autenticación:** Restringir las reglas de `pg_hba.conf` y deshabilitar métodos de autenticación débiles.
* **Desactivación de Funcionalidades:** Deshabilitar extensiones vulnerables mediante `ALTER SYSTEM` o eliminándolas de `shared_preload_libraries`.

#### Fase 3.2.3: Validación en Staging
* **Testing en Clon:** Desplegar el parche en un entorno de staging que replique el esquema y la configuración de producción.
* **Pruebas de Regresión:** Pruebas de carga para verificar que no haya degradación de rendimiento.
* **Verificación del Rollback:** Validar el procedimiento de rollback antes de intervenir en producción.

#### Fase 3.2.4: Aplicación del Parche en Producción
Para actualizaciones de versión menor de PostgreSQL (por ejemplo, 16.13 -> 16.14), una simple actualización del paquete más el reinicio del servicio es suficiente, con menos de 30 segundos de inactividad:
```bash
sudo dnf update postgresql16
sudo systemctl restart postgresql
```
Para actualizaciones de versión mayor (por ejemplo, 15 -> 16), se requiere `pg_upgrade` o una migración mediante replicación lógica. Este proceso es significativamente más complejo: implica una planificación cuidadosa, pruebas exhaustivas y una ventana de mantenimiento considerablemente más extensa; no debe tratarse de la misma manera que una actualización de versión menor.

En arquitecturas de alta disponibilidad con nodo primario y réplicas:
1. Aplicar el parche primero en el nodo standby.
2. Realizar un failover controlado (switchover).
3. Aplicar el parche en el antiguo primario (ahora standby).
