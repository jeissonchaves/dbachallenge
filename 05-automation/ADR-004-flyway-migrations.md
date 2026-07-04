# Registro de Decisión de Arquitectura (ADR)
## ADR-004: Versionamiento de Esquema y Migraciones de Base de Datos con Flyway

* **Estado:** Aprobado
* **Fecha:** 2026-07-03
* **Autor:** DBA / DevOps Lead

---

## Contexto
El equipo de desarrollo realiza cambios continuos de esquema (DDL) y requiere asegurar que las modificaciones de la base de datos se apliquen de forma consistente, controlada y sin dependencias de ejecuciones manuales en produccion.

## Decisión
Se adopto **Flyway** como la herramienta oficial para la gestion y versionamiento de migraciones de base de datos, integrada directamente en los pipelines de CI/CD.

### Razones tecnicas:
1. **Migrations Basadas en Archivos (SQL-based Versioned Migrations):** Los cambios se escriben en archivos SQL planos nombrados secuencialmente (e.g. `V1__create_schema.sql`, `V2__add_index.sql`), lo que permite que vivan en el repositorio Git junto al codigo de la aplicacion.
2. **Tabla de Metadatos de Control (`flyway_schema_history`):** Registra de forma inalterable dentro de la base de datos que migraciones se han aplicado, la fecha de ejecucion, el hash del archivo y el estado (exito/error), previniendo ejecuciones duplicadas.
3. **Soporte para Rollback (Undo Migrations):** Permite asociar scripts de reversado (`U1__rollback.sql`) para retornar la base de datos a su estado anterior en caso de fallos.

## Consecuencias
- **Ventajas:** Eliminacion del riesgo de ejecuciones manuales de SQL en produccion, integracion nativa en pipelines CI/CD y trazabilidad total del historico de cambios de esquema en Git.
- **Desventajas:** Requiere disciplina por parte del equipo para nunca modificar un archivo de migracion que ya haya sido aplicado en algun entorno (deben crearse nuevas versiones).
