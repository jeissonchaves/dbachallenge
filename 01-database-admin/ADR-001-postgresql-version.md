# Registro de Decisión de Arquitectura (ADR)
## ADR-001: Elección de la versión del motor de base de datos (PostgreSQL 16)

* **Estado:** Aprobado
* **Fecha:** 2026-07-02
* **Autor:** DBA Team / Architect

---

## Contexto
El e-commerce requiere un motor de base de datos relacional de codigo abierto robusto, con soporte LTS (Long Term Support) y con caracteristicas avanzadas de particionamiento, concurrencia y seguridad para manejar transacciones intensivas.

## Decisión
Se selecciono **PostgreSQL 16** como el motor de base de datos estandar para todos los entornos del proyecto.

### Razones tecnicas de la eleccion:
1. **Rendimiento de Consultas Concurrentes:** PostgreSQL 16 incluye mejoras en la paralelizacion de consultas, agregando soporte para ejecuciones en paralelo de joins de tipo hash y agregados, reduciendo la latencia en queries analiticas complejas.
2. **Optimizacion de Logical Replication:** Permite la aplicacion de replicacion logica desde standby nodes, liberando recursos en el primary node.
3. **Seguridad y Monitoreo:** Introduce mejoras en la monitorizacion del rendimiento mediante nuevas estadisticas en `pg_stat_io`, y mayor integracion con extensiones de seguridad como `pgAudit`.
4. **Ciclo de Vida:** Siendo una version reciente y estable, garantiza soporte oficial de parches de seguridad de la comunidad hasta noviembre de 2028.

## Consecuencias
- **Ventajas:** Excelente rendimiento de lectura/escritura concurrente, soporte para TLS v1.3 nativo y acceso a las ultimas optimizaciones del planificador de consultas.
- **Desventajas/Limitaciones:** Requiere compilacion manual de ciertas extensiones legacy que aun no estan totalmente migradas a la sintaxis del catalogo interno de la version 16.
