# Sección 9 — Documentación y Mejora Continua

Esta sección responde a los requerimientos de la prueba técnica de DBA sobre gobernanza, documentación viva y control de versiones, además de servir como índice para guiar al evaluador hacia la ubicación de todos los documentos y decisiones de arquitectura en el repositorio.

---

## 1. Gobernanza de Bases de Datos

### 1.1 ¿Por qué es importante documentar cada cambio en la base de datos (DDL, parámetros, usuarios)?

En un entorno de producción transaccional de nivel empresarial, la base de datos es el componente con mayor estado de la infraestructura. Modificar la base de datos sin un registro formal y auditable introduce riesgos críticos. La documentación detallada de cada cambio es necesaria por las siguientes razones:

1. **Diagnóstico Acelerado de Incidentes (Trazabilidad y Correlación):**
   * Cuando se presenta una degradación del servicio o una caída (como en el escenario P1 de la Sección 7), la primera pregunta del equipo de respuesta a incidentes es: *¿Qué cambió recientemente?*
   * Si existe un historial de cambios detallado (Changelog), el DBA de guardia puede verificar de inmediato si la caída se correlaciona con la aplicación de un DDL (e.g. un `CREATE INDEX` no concurrente que bloqueó escrituras) o un ajuste paramétrico en `postgresql.conf` (e.g. un aumento desmesurado de `shared_buffers` que causó el apagado del proceso por falta de memoria RAM).

2. **Evitar la Desviación de Configuración (Configuration Drift):**
   * En sistemas con múltiples entornos (Desarrollo, Staging, Producción), las modificaciones manuales ("ad-hoc") e indocumentadas provocan que los ambientes diverjan.
   * Si un parámetro crítico se modifica directamente en la base de datos de producción mediante comandos `ALTER SYSTEM` pero no se registra ni se replica en las plantillas de infraestructura como código (Terraform), dicha optimización se perderá durante el próximo mantenimiento, escalado de almacenamiento o reconstrucción del nodo.

3. **Auditoría, Seguridad y Cumplimiento Regulatorio (Compliance):**
   * El control de accesos de usuarios y asignaciones de roles (como la creación de `analyst_user` y políticas RLS en la Sección 6) impacta la seguridad de los datos sensibles de los clientes.
   * Regulaciones internacionales (como PCI-DSS para e-commerce o GDPR para privacidad de datos) exigen un registro inalterable de **quién** solicitó los privilegios, **qué** accesos específicos se otorgaron, **quién** aprobó el cambio y **cuándo** se revocará el acceso durante el proceso de desvinculación (offboarding).

4. **Garantizar un Plan de Retorno (Rollback):**
   * Toda migración de base de datos documentada debe incluir de forma obligatoria un script de reversión validado. Esto evita la toma de decisiones improvisadas bajo presión durante una ventana de mantenimiento fallida.

---

### 1.2 ¿Cómo mantener una documentación viva, accesible y alíneada con el control de versiones del equipo?

Para asegurar que la documentación técnica evolucione al mismo ritmo que el código de la aplicación y nunca quede obsoleta, implementamos la metodología de **Documentation-as-Code (DocAC)**:

1. **Sincronización en el Repositorio Git (Single Source of Truth):**
   * Toda la documentación (runbooks, diagramas, manuales y ADRs) se redacta en formato Markdown y se almacena en el repositorio de código en el directorio correspondiente a su tema.
   * Cualquier cambio o actualización en un proceso o arquitectura requiere abrir un **Pull Request (PR)**, el cual debe ser revisado y aprobado por pares antes de ser fusionado en la rama principal (`main`).

2. **Database-as-Code (DbAC):**
   * Las migraciones de base de datos se versionan estrictamente utilizando herramientas como **Flyway** (como se detalla en la Sección 5).
   * Los scripts DDL (`V1__schema.sql`, `V2__indexes.sql`) se suben a Git, de modo que el historial de Git funciona como el registro definitivo del estado de la base de datos a lo largo del tiempo.

3. **Registros de Decisiones de Arquitectura (ADRs - Architecture Decision Records):**
   * Cada decisión crítica de diseño (e.g. la versión de Postgres, pgBackRest, PMM o Flyway) se documenta en un archivo Markdown corto que se ubica directamente en la sección correspondiente del repositorio. Esto permite que la documentación de las decisiones esté acoplada a la parte física del proyecto que afecta.

4. **Automatización en el Pipeline de Integración Continua (CI/CD):**
   * La documentación del diccionario de datos (esquema, tablas, columnas) se autogenera leyendo los comentarios nativos de PostgreSQL (`COMMENT ON TABLE...`).
   * En cada despliegue, el pipeline de CI/CD ejecuta herramientas como **SchemaSpy** para generar diagramas ERD interactivos actualizados en formato HTML de forma automática, eliminando el mantenimiento manual de diagramas de diseño estáticos.

---

## 2. Índice y Ubicación de Documentos en el Repositorio

Para evitar la duplicación de información y mantener un repositorio limpio, cada documento, decisión de arquitectura y runbook operativo ha sido colocado en su sección correspondiente. El evaluador puede navegar directamente a cada uno de ellos a través de los siguientes enlaces:

### 2.1 Decisiones de Arquitectura (ADRs)
- **[ADR-001 — Versión del Motor PostgreSQL (LTS 16)](../01-database-admin/ADR-001-postgresql-version.md):** Justificación y ventajas de PostgreSQL 16. Ubicado en la sección de Administración.
- **[ADR-002 — pgBackRest como Herramienta de Backup](../03-backup-recovery/ADR-002-pgbackrest-vs-pgdump.md):** Elección de backups físicos frente a dumps. Ubicado en la sección de Backups.
- **[ADR-003 — Monitoreo con Percona PMM](../04-monitoring/ADR-003-pmm-monitoring.md):** Centralización de métricas y alertas. Ubicado en la sección de Monitoreo.
- **[ADR-004 — Flyway para Migraciones CI/CD](../05-automation/ADR-004-flyway-migrations.md):** Automatización de cambios DDL en pipelines. Ubicado en la sección de Automatización.
- **[ADR-005 — Arquitectura Híbrida de Base de Datos](../08-cloud/ADR-005-ec2-plus-rds.md):** Separación de desarrollo (EC2) y producción (RDS). Ubicado en la sección Cloud.

### 2.2 Diagramas Técnicos (Mermaid)
- **[Diagrama Entidad-Relación (ERD)](../01-database-admin/erd-ecommerce.md):** Modelo de datos en 3NF del e-commerce. Ubicado en la sección de Administración.
- **[Diagrama de Arquitectura AWS](../08-cloud/docs/aws-architecture-diagram.md):** Topología híbrida de red (EC2, PMM, Túneles, RDS y Secrets Manager). Ubicado en la sección Cloud.

### 2.3 Runbooks Operacionales e Incidentes
- **[Manual de Onboarding para DBAs](./onboarding-dba.md):** Guía de inducción técnica para nuevos integrantes del equipo. Ubicado en esta sección de Gobernanza.
- **[Checklist de Mantenimiento Diario (Daily Checks)](../07-incident-management/runbooks/daily-checks.md):** Rutina diaria del DBA de guardia. Ubicado en la sección de Incidentes.
- **[Runbooks de Incidentes Críticos (P1/P2)](../07-incident-management/README.md#resumen-de-severidades-y-runbooks):** Manuales para resolver caídas de servicio, bloqueos, pérdida de conexiones y corrupción de datos. Ubicado en la sección de Incidentes.
- **[Manual de Recuperación PITR](../03-backup-recovery/disaster_recovery_guide.md):** Procedimiento para restaurar datos tras un desastre. Ubicado en la sección de Backups.

### 2.4 Control e Historial
- **[Historial de Cambios (Change Log)](./change-log.md):** Registro vivo y auditable de todos los cambios de base de datos. Ubicado en esta sección de Gobernanza.
- **[Glosario de Términos DBA](./glossary.md):** Glosario con la definición de todos los conceptos técnicos y acrónimos utilizados en esta prueba. Ubicado en esta sección de Gobernanza.
