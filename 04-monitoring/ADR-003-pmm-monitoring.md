# Registro de Decisión de Arquitectura (ADR)
## ADR-003: Centralización del Monitoreo y Alerting con Percona PMM

* **Estado:** Aprobado
* **Fecha:** 2026-07-03
* **Autor:** DBA Team

---

## Contexto
El equipo de operaciones requiere visibilidad completa en tiempo real de las metricas del sistema operativo y de la base de datos (CPU, disco, memoria, query execution times, locks, etc.) para identificar cuellos de botella y actuar ante incidentes de forma proactiva.

## Decisión
Se selecciono **Percona Monitoring and Management (PMM)** como la plataforma unica de observabilidad y alertas del proyecto, desplegando el PMM Server en Docker local y conectando los clientes mediante tuneles seguros.

### Razones tecnicas:
1. **Monitoreo especializado en PostgreSQL:** PMM integra de forma nativa exportadores para PostgreSQL (`postgres_exporter`) y analisis profundo de consultas con Query Analytics (QAN), facilitando la deteccion de queries lentas.
2. **Grafana y Prometheus integrados:** Evita la complejidad de instalar, configurar y mantener de forma separada Prometheus para almacenamiento de metricas y Grafana para visualizacion.
3. **Alertmanager nativo:** Permite definir reglas de alerta avanzadas y configurar receptores multicanal (Slack, PagerDuty, Email) desde una interfaz centralizada.

## Consecuencias
- **Ventajas:** Visibilidad completa de performance sin costo de licenciamiento de software comercial (Open Source), facil de integrar con alertas en Slack.
- **Desventajas:** El servidor PMM requiere recursos de CPU/RAM significativos, por lo que debio ser desplegado fuera de la instancia EC2 de desarrollo para no saturar su capacidad limitada de 1 GB RAM.
