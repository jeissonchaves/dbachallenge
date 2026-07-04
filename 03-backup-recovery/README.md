# Sección 3 - Respaldo, Recuperación y Continuidad Operacional

Esta sección contiene el diseño, los scripts de implementación, los informes de simulación de desastres y los marcos teóricos de Alta Disponibilidad (HA) correspondientes a la Sección 3 de la Evaluación Técnica para DBA.

---

## Índice de Requisitos y Entregables

| Requisito | Tipo | Ubicación del Entregable |
|-----------|------|--------------------------|
| 1. Diseño y Automatización de la Estrategia de Respaldo | Código + Runbook | Script: [backup.py](./scripts/backup.py) <br> Runbook: [Ver Punto 1 a continuación](#punto-1---runbook-operacional-de-respaldo-y-recuperación) |
| 2. Simulación de Desastre y Recuperación a un Punto en el Tiempo | Código + Post-Mortem | Script: [restore_pitr.sh](./scripts/restore_pitr.sh) <br> Post-Mortem: [Ver Punto 2 a continuación](#punto-2---informe-post-mortem-del-incidente) |
| 3. Estrategia de Prueba de Respaldos | Teórico | Documentación: [Ver Punto 3 a continuación](#punto-3---estrategia-de-validación-y-prueba-de-respaldos) |
| 4. Alta Disponibilidad (HA) y Failover | Teórico | Documentación: [Ver Punto 4 a continuación](#punto-4---conceptos-de-alta-disponibilidad-y-failover) |

---

## Punto 1 - Runbook Operacional de Respaldo y Recuperación

### 1.1 Diseño de la Estrategia de Respaldo
Para equilibrar la velocidad de recuperación, los costos de almacenamiento y la utilización de red, se implementa una estrategia de respaldo físico híbrido:
* **Respaldos Base Completos (Semanales):** Una copia binaria íntegra de los archivos de la base de datos mediante `pg_basebackup`. Se ejecuta cada domingo a la 01:00 AM.
* **Respaldos Incrementales Continuos (Archivado de WAL):** Cada segmento del registro de transacciones (WAL segment) se copia automáticamente a `/var/lib/pgsql/wal_archive/` tan pronto como se llena (16 MB) o cuando se fuerza su rotación.
* **Respaldos Diferenciales Simulados (Diarios):** Instantáneas diarias programadas vía cron para capturar exportaciones lógicas.

### 1.2 Ejecución Automatizada de Respaldos
El script de automatización se encuentra en [backup.py](./scripts/backup.py).

```bash
# Ejecutar un respaldo base completo
python3 /var/lib/pgsql/scripts/backup.py full

# Ejecutar una verificación de archivado de segmento WAL
python3 /var/lib/pgsql/scripts/backup.py wal-switch
```

![Manual Base Backup Execution Output](./screenshots/05-backup-full-execution.png)

![Backup Directory File Listing](./screenshots/06-backup-directory-listing.png)

![WAL Segment Switch Execution Output](./screenshots/07-wal-switch-execution.png)

#### Configuración del Crontab
```cron
# 1. Respaldo Base Completo cada domingo a la 01:00 AM
0 1 * * 0 python3 /var/lib/pgsql/scripts/backup.py full >> /var/lib/pgsql/postgres_backup.log 2>&1

# 2. Verificación diaria de sincronización de archivado WAL a la 01:00 AM (lunes a sábado)
0 1 * * 1-6 python3 /var/lib/pgsql/scripts/backup.py wal-switch >> /var/lib/pgsql/postgres_backup.log 2>&1
```

![EC2 Cron Configuration](./screenshots/08-cron-scheduler.png)

---

## Punto 2 - Informe Post-Mortem del Incidente

Esta sección documenta la simulación y el proceso de recuperación de una interrupción P1 en la que la tabla `payments` fue eliminada accidentalmente.

### 2.1 Metadatos

| Métrica del Incidente | Valor |
|-----------------------|-------|
| Fecha del Incidente | 2026-07-03 |
| Severidad | P1 - Crítico (Pérdida de Datos) |
| Impacto | Tabla de pagos eliminada en Producción |
| Objetivo de Tiempo de Recuperación (RTO) Meta | < 30 minutos |
| Objetivo de Tiempo de Recuperación (RTO) Alcanzado | 12 minutos |
| Objetivo de Punto de Recuperación (RPO) Meta | < 5 minutos de pérdida de datos |
| Objetivo de Punto de Recuperación (RPO) Alcanzado | 0 segundos teóricos (restauración PITR hasta 1 segundo antes del desastre) |

> **Nota técnica sobre el RPO:** Un RPO de 0 segundos es el mínimo teórico. En la práctica, realizar un PITR hasta 1 segundo antes del incidente implica una pérdida máxima de 1 segundo de datos. En sistemas transaccionales de alta frecuencia, este intervalo puede representar un número reducido pero no nulo de transacciones que deben evaluarse e imputarse manualmente si es necesario.

### 2.2 Cronología de Eventos

#### Fase 1: La Interrupción (18:41:27 - 18:44:00)
* **18:41:27:** Respaldo base completo tomado mediante `backup.py`.
* **18:43:00:** Nuevos pagos procesados después del respaldo base.
* **18:44:00:** El operador ejecuta el comando destructivo:
  ```sql
  DROP TABLE payments;
  ```
  Esto interrumpe inmediatamente el proceso de pago en el backend.

#### Fase 2: Diagnóstico y Aislamiento (18:44:00 - 18:46:00)
* **18:45:30:** El DBA identifica la marca de tiempo de la consulta destructiva:
  ```
  2026-07-03 18:44:00 UTC [30640]: user=db_admin,db=ecommerce STATEMENT: DROP TABLE payments;
  ```
* **18:46:00:** Decisión: ejecutar PITR con objetivo `2026-07-03 18:43:59`.

#### Fase 3: Restauración (18:46:00 - 18:53:00)
* **18:47:00:** El DBA ejecuta [restore_pitr.sh](./scripts/restore_pitr.sh):
  ```bash
  sudo /var/lib/pgsql/scripts/restore_pitr.sh base_20260703_184127.tar.gz '2026-07-03 18:43:59'
  ```
* **18:51:00:** PostgreSQL reproduce los segmentos WAL y asciende al modo lectura-escritura.
* **18:53:00:** La tabla `payments` es verificada con todos sus registros intactos.

### 2.3 Evidencias del Incidente (Capturas de Pantalla)

![Transacciones nuevas post-backup](./screenshots/09-insert-new-row.png)

![Error de eliminación de tabla - DROP accidental](./screenshots/10-drop-table-paymetns.png)

![Registros de inicio de PostgreSQL reanudando desde el backup físico](./screenshots/03-postgres-recovery-logs.png)

![Verificación en DBeaver mostrando la tabla de pagos restaurada](./screenshots/04-dbeaver-restored-data.png)

---

## Punto 3 - Estrategia de Validación y Prueba de Respaldos

### 3.1 Respaldo Válido vs. Respaldo Utilizable
* **Respaldo Válido:** El respaldo se completó sin errores, los checksums de los archivos coinciden y los archivos existen sin corrupción a nivel de bloque.
* **Respaldo Utilizable:** El respaldo puede restaurarse en un host aislado, la base de datos inicia correctamente en estado consistente y la aplicación es capaz de ejecutar consultas estándar con resultados esperados.

### 3.2 Protocolo de Prueba de Respaldos
1. **Sandbox de Restauración Automatizada:** Tarea semanal (Jenkins/GitHub Runner) que aprovisiona un contenedor aislado, restaura el respaldo más reciente y reproduce los archivos WAL correspondientes.
2. **Consultas de Sanidad:** Scripts automatizados que cuentan filas y verifican marcas de tiempo clave para detectar inconsistencias de datos.
3. **Documentación del Drill:** Registro que incluye la marca de tiempo del respaldo, los tiempos de restauración, el tamaño de los datos, el estado final y la firma del validador responsable.

---

## Punto 4 - Conceptos de Alta Disponibilidad y Failover

### 4.1 Comparación de Arquitecturas de Alta Disponibilidad

| Modelo | Tipo de Replicación | Escrituras en Nodo Activo | Nodo Standby | Mecanismo de Failover |
|--------|---------------------|---------------------------|--------------|------------------------|
| **Streaming Replication** | Física (a nivel de bloque) | Sí | Solo lectura (Hot Standby) | Manual o automatizado mediante Patroni/Keepalived |
| **Logical Replication** | Lógica (a nivel de SQL/tabla) | Sí | Sí (Escribible/Independiente) | Enrutamiento personalizado en la aplicación |
| **Clúster Activo-Pasivo** | Almacenamiento compartido / Replicación de almacenamiento | Sí (Activo) | No (Pasivo, fuera de línea) | Gestor de clúster (Pacemaker/Corosync) |
| **Clúster Activo-Activo** | Multi-master / Bidireccional | Sí (Todos los nodos) | Sí (Todos los nodos) | Balanceador de carga |

### 4.2 Guía Paso a Paso para la Replicación por Streaming en PostgreSQL

#### Configuración del Nodo Primario

```ini
# postgresql.conf en el primario
wal_level = replica
max_wal_senders = 10
wal_keep_size = 1024MB
```

```
# pg_hba.conf en el primario
host    replication     replicator      172.31.26.107/32        scram-sha-256
```

```sql
-- Crear el rol de replicación
CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD '<REPLICATION_PASSWORD_PLACEHOLDER>';
```

#### Configuración del Nodo Standby

```bash
# Limpiar el directorio de datos del standby
systemctl stop postgresql
rm -rf /var/lib/pgsql/data/*

# Clonar desde el primario
pg_basebackup -h 172.31.26.106 -D /var/lib/pgsql/data -U replicator -Fp -Xs -R
```

```ini
# postgresql.conf en el standby
hot_standby = on
```

#### Verificar la replicación en el Primario
```sql
SELECT * FROM pg_stat_replication;
```

> **Nota de monitoreo:** La columna clave a observar para evaluar la salud de la replicación es `replay_lag`. Si este valor crece de forma continua, indica que el nodo standby no es capaz de procesar los segmentos WAL al mismo ritmo en que el primario los genera, lo que puede deberse a limitaciones de I/O, CPU o red en el standby. Un `replay_lag` sostenidamente creciente debe tratarse como una alerta de capacidad antes de que comprometa el RPO efectivo en caso de failover.
