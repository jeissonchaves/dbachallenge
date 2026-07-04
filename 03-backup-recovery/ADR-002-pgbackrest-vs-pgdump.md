# Registro de Decisión de Arquitectura (ADR)
## ADR-002: pgBackRest para copias de seguridad físicas frente a pg_dump

* **Estado:** Aprobado
* **Fecha:** 2026-07-02
* **Autor:** DBA Team

---

## Contexto
El e-commerce opera 24/7 y requiere garantizar una perdida de datos minima ante desastres (RPO bajo) y una recuperacion rapida (RTO bajo), lo que hace inviables los respaldos logicos diarios debido al tamano y la interrupcion del servicio.

## Decisión
Se selecciono **pgBackRest** como la herramienta principal para la estrategia de respaldos en el servidor EC2 autogestionado, complementado con el archivado continuo de logs WAL, en lugar de depender unicamente de exportaciones logicas (`pg_dump`).

### Razones tecnicas:
1. **Respaldos Fisicos Continuos (WAL Archiving):** Permite realizar Point-in-Time Recovery (PITR) al segundo exacto, reduciendo el RPO a segundos en caso de desastres.
2. **Backups Incrementales y Diferenciales:** pgBackRest solo copia los bloques de datos modificados desde el ultimo respaldo, reduciendo de forma significativa el consumo de ancho de banda y almacenamiento en S3.
3. **Compresion y Multithreading:** Ejecuta operaciones de copia y compresion en paralelo utilizando multiples cores de CPU, lo que acelera el backup de bases de datos de gran volumen.
4. **Verificacion de Integridad:** Valida los checksums de las paginas de datos durante la ejecucion del backup, identificando corrupcion de forma proactiva.

## Consecuencias
- **Ventajas:** RPO cercano a cero, RTO optimizado, menor almacenamiento y consumo de red.
- **Desventajas:** Requiere mayor complejidad de configuracion inicial y un volumen de almacenamiento dedicado para el archivo de logs WAL.
