# Proceso ITIL — Gestion de Incidentes, Problemas y Cambios de Base de Datos

Este documento define el marco de trabajo basado en ITIL (Information Technology Infrastructure Library) para la administracion de incidentes, problemas y cambios en el entorno de bases de datos de Lite Thinking E-Commerce.

---

## 1. Gestion de Incidentes (Incident Management)

La Gestion de Incidentes se centra en **restaurar la operacion normal del servicio tan rapido como sea posible**, minimizando el impacto adverso en las operaciones de negocio y asegurando que se mantengan los niveles acordados de calidad del servicio (SLAs).

### 1.1 Ciclo de Vida del Incidente de Base de Datos

```
[Deteccion / Alerta] 
       │
       ▼
[Registro y Clasificacion] (Ticket P1/P2/P3/P4)
       │
       ▼
[Diagnostico Inicial] (Uso de Runbooks)
       │
       ├─────────────────────────┐
       ▼                         ▼
[Resolucion / Mitigacion]  [Escalacion] (A L2/L3 si supera SLA)
       │
       ▼
[Verificacion de Servicio] (Sanity Checks SQL)
       │
       ▼
[Cierre del Ticket]
```

### 1.2 Clasificacion de Severidad y Tiempos de Respuesta

Para priorizar de forma objetiva los incidentes de base de datos, se aplica la siguiente matriz de clasificacion:

| Severidad | Nombre | Criterio de Impacto | Tiempo Limite de Respuesta (TTA) | Tiempo Objetivo de Resolucion (TTR) | Canal de Notificacion |
|---|---|---|---|---|---|
| **P1** | Critico | Base de datos completamente inaccesible. Perdida de datos activa. Fallo del nodo primario sin failover automatico. El negocio esta detenido. | < 15 minutos | < 4 horas | PagerDuty, Slack (#incidents-p1), Llamada telefonica |
| **P2** | Alto | Degradacion severa del rendimiento (e.g. locks bloqueando mas del 30% de transacciones). Fallo de replica de lectura. | < 30 minutos | < 8 horas | PagerDuty, Slack (#alerts-db) |
| **P3** | Medio | Falla en ejecucion de backups (pero se tiene consistencia), fallas de jobs de mantenimiento cron. Existe un workaround viable. | < 2 horas | < 3 dias | Slack (#db-ops), Jira Service Desk |
| **P4** | Bajo | Consultas del equipo de desarrollo, solicitudes de creacion de usuarios en staging, sugerencias de optimizacion. | < 24 horas | < 2 semanas | Jira Service Desk, Email |

---

## 2. Gestion de Problemas (Problem Management)

La Gestion de Problemas se encarga de **identificar la causa raiz de uno o mas incidentes**, proponer soluciones definitivas y prevenir incidentes recurrentes.

### 2.1 Metodologia de Causa Raiz
Para cada incidente de severidad **P1** o **P2**, el DBA lidera un analisis postmortem utilizando la metodologia de los **5 Porques** (5 Whys) para rastrear el fallo fisico/logico hasta un problema de proceso o diseno de arquitectura. El resultado se plasma en un documento de Postmortem oficial.

### 2.2 Known Error Database (KEDB)
Los incidentes resueltos cuya causa raiz requiere desarrollos a largo plazo o cambios estructurales se registran en la Base de Datos de Errores Conocidos (KEDB). Esto permite al equipo de soporte de primer nivel aplicar soluciones temporales (workarounds) documentadas y validadas por DBAs.

Ejemplos de entradas KEDB para PostgreSQL:

* **KEDB-DB-001 (Disco lleno por WAL):**
  * *Workaround:* Ejecutar `pg_archivecleanup` sobre el directorio local de archivado.
  * *Solucion Definitiva:* Expandir almacenamiento EBS AWS y ajustar `checkpoint_timeout = 5min` en `postgresql.conf`.
* **KEDB-DB-002 (Deadlock de Transacciones):**
  * *Workaround:* Ejecutar `pg_terminate_backend(pid)` para liberar la sesion bloqueante.
  * *Solucion Definitiva:* Modificar el codigo de la aplicacion para asegurar un orden secuencial identico en las sentencias de modificacion de tablas.

---

## 3. Gestion de Cambios (Change Management)

Cualquier modificacion estructural o parametrica en las bases de datos de produccion debe pasar por el proceso de Gestion de Cambios para mitigar el riesgo operativo.

### 3.1 Clasificacion de Cambios en Base de Datos

* **Cambios Estandar:** Cambios de bajo riesgo, repetitivos e incorporados a runbooks aprobados (e.g., reindexacion programada de tablas, actualizacion periodica de estadisticas con `ANALYZE`, creacion de roles de lectura basicos). No requieren aprobacion individual del CAB.
* **Cambios Normales:** Cambios significativos que requieren revision del Change Advisory Board (CAB) (e.g., modificacion de parametros estaticos en `postgresql.conf` como `shared_buffers`, migraciones DDL estructurales, upgrades menores del motor PostgreSQL).
* **Cambios de Emergencia:** Cambios aplicados para resolver o prevenir un incidente critico P1 (e.g., aplicar un hotfix de seguridad, expandir el disco en AWS ante una caida inminente). Se aprueban verbalmente por el CTO/DBA Manager y el documento RFC se registra retroactivamente dentro de las 24 horas posteriores.

### 3.2 Proceso para Cambios de Esquema (DDL) y Parametros

Para asegurar la continuidad del servicio, todo cambio normal debe cumplir con los siguientes entregables antes de ser aplicado en produccion:
1. **RFC (Request for Change) registrado:** Incluyendo descripcion tecnica, justificacion, analisis de impacto y riesgos.
2. **Plan de Rollback documentado:** Script SQL exacto o procedimiento para deshacer el cambio de forma limpia e inmediata en caso de fallo.
3. **Validacion en Staging:** Captura de pantalla o logs que confirmen que el cambio se aplico con exito en un entorno identico a produccion.
4. **Ventana de Mantenimiento:** Programada en horas de baja transaccionalidad (e.g., domingos 02:00 - 05:00 local).

---

## 4. Matriz de Escalacion del Incidente

Cuando un incidente no es resuelto dentro de los tiempos estipulados por el SLA o la complejidad del diagnostico excede la capacidad del primer interviniente, se activa la siguiente matriz de escalacion:

| Nivel de Escalacion | Rol Responsable | Criterio de Activacion | Metodo de Contacto |
|---|---|---|---|
| **L1 (Primera Linea)** | DBA On-Call | Alarma del sistema (PMM) o reporte inicial. Inicia diagnostico y ejecucion de runbooks. | PagerDuty / Slack Alert |
| **L2 (Soporte Senior)** | DBA Senior | El incidente no se resuelve en 30 minutos, o se sospecha corrupcion fisica de archivos del cluster. | PagerDuty escalado / Slack directo |
| **L3 (Arquitectura)** | Lead DBA / System Architect | El incidente supera los 60 minutos, requiere decisiones de restauracion a gran escala (DR / PITR completo) o perdida de datos. | Llamada directa / Teams |
| **L4 (Direccion)** | CTO / Director de Ingenieria | Incidente supera las 2 horas. Afectacion total y publica del core del negocio. Requiere comunicacion oficial de relaciones publicas. | Llamada telefonica directa |
| **Soporte Externo** | AWS Support (Enterprise) | Problemas de infraestructura de red de AWS, fallas de hardware en hipervisor de EC2 o degradacion del storage EBS. | Ticket de soporte AWS (Severidad Critica) |
