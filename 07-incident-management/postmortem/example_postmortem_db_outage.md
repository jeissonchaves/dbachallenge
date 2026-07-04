# Postmortem — Base de Datos Inaccesible por Disco Lleno (WAL) — 2026-07-05

## Metadatos del Incidente

| Parametro | Valor |
|---|---|
| ID del Incidente | INC-2026-0705-001 |
| Fecha/Hora de Inicio | 2026-07-05 03:47:00 UTC |
| Fecha/Hora de Finalizacion | 2026-07-05 05:04:00 UTC |
| Duracion Total | 77 minutos (1 hora y 17 minutos) |
| Severidad | P1 - Critico (Interrupcion total del servicio) |
| Sistemas/Servicios Afectados | PostgreSQL 16 (Instancia EC2), API de Checkout, API de Clientes, Frontend de e-commerce |
| DBA Responsable | DBA On-Call |
| Estado del Incidente | Cerrado (Mitigado y Cambio de Configuracion Aplicado) |

---

## Resumen Ejecutivo

El domingo 5 de julio de 2026 a las 03:47:00 UTC, el motor de monitoreo Percona Monitoring and Management (PMM) de produccion disparo una alerta indicando la perdida de conexion a la base de datos `ecommerce`. Simultaneamente, los servidores de la aplicacion de checkout comenzaron a reportar errores `Connection refused` (error psql/TCP en puerto 5432).

El DBA On-Call accedio a la instancia EC2 (`32.194.43.50`) y detecto que la particion `/var/lib/pgsql` habia alcanzado el 100% de capacidad. Esto impidio que PostgreSQL escribiera nuevos segmentos de Write-Ahead Logging (WAL), provocando la caida del proceso del servidor de base de datos. La acumulacion de archivos WAL se debio a una configuracion suboptima de `checkpoint_timeout` (30 minutos) que provoco una gran cantidad de archivos WAL pendientes de reciclar, agravado por fallas silenciosas en la sincronizacion del script de archivado hacia el volumen externo.

El servicio fue restaurado liberando espacio de forma segura utilizando `pg_archivecleanup` en el directorio de archivo de WAL, permitiendo el arranque y recuperacion (crash recovery) de PostgreSQL. Posteriormente, se realizo una expansion en caliente del volumen EBS de AWS de 20 GB a 40 GB y se redujo el intervalo de checkpoint a 5 minutos para reciclar WAL de manera mas agresiva.

---

## Linea de Tiempo del Incidente (UTC)

| Timestamp (UTC) | Evento / Accion | Responsable | Estado |
|---|---|---|---|
| 03:47:00 | PMM reporta alarma critical: `Postgres Down` y `Disk Space Utilization > 99%`. | Sistema PMM | Detectado |
| 03:49:15 | DBA On-Call es notificado via canal de alertas en Slack y procede a conectarse por SSH a la EC2. | DBA On-Call | Investigando |
| 03:52:10 | Conexion exitosa a la EC2. Ejecucion de `df -h` confirma que `/dev/nvme0n1p1` montado en `/` esta al 100%. | DBA On-Call | Investigando |
| 03:55:00 | Inspeccion de logs (`/var/lib/pgsql/data/log/postgresql-*.log`) revela: `PANIC: could not write to file "pg_wal/xlogtemp.xxxxx": No space left on device`. | DBA On-Call | Investigando |
| 03:58:30 | Identificacion de causa raiz: acumulacion de 850+ archivos WAL en `pg_wal` y en el directorio local de archivado. | DBA On-Call | Identificado |
| 04:02:15 | Se ejecuta de forma segura `pg_archivecleanup` para eliminar segmentos de WAL viejos que ya habian sido procesados y confirmados. Se liberan 6.2 GB. | DBA On-Call | Mitigando |
| 04:05:00 | Intento de arranque del servicio: `sudo systemctl start postgresql`. Postgres inicia en modo de crash recovery. | DBA On-Call | Mitigando |
| 04:08:45 | PostgreSQL completa el replay del WAL consistente y comienza a aceptar conexiones read-write. Logs confirman: `database system is ready to accept connections`. | DBA On-Call | Mitigando |
| 04:12:00 | DBA ejecuta queries de sanity check. Se confirma consistencia de datos y que la aplicacion e-commerce vuelve a procesar checkouts. | DBA On-Call | Mitigando |
| 04:18:00 | DBA inicia la expansion del volumen de almacenamiento EBS de la EC2 en AWS Console (de 20 GB a 40 GB) para prevenir recurrencia inmediata. | DBA On-Call | Mitigando |
| 04:25:30 | AWS confirma la modificacion del volumen. Se ejecuta en caliente `sudo xfs_growfs /` (sistema de archivos XFS) logrando la expansion a 40 GB sin downtime. | DBA On-Call | Mitigando |
| 04:34:00 | DBA edita `/var/lib/pgsql/data/postgresql.conf` para ajustar `checkpoint_timeout = 5min` y `max_wal_size = 2GB`, forzando a PostgreSQL a reciclar WAL mas rapido. | DBA On-Call | Mitigando |
| 04:45:00 | Ejecucion de `SELECT pg_reload_conf();` para aplicar cambios dinamicamente. Se verifica en PMM que el uso de disco es de 31%. | DBA On-Call | Mitigando |
| 05:04:00 | Pruebas de integracion completadas con exito. Canal Slack notificado del cierre definitivo. | DBA On-Call | Cerrado |

---

## Analisis de Causa Raiz (5 Whys)

1. **¿Por que fallo la base de datos?**
   * *Respuesta:* PostgreSQL se detuvo abruptamente (PANIC) al no poder escribir en el Write-Ahead Log (WAL).
2. **¿Por que no pudo escribir en el WAL?**
   * *Respuesta:* La particion de disco que contiene `/var/lib/pgsql/data` se lleno al 100% de su capacidad.
3. **¿Por que se lleno el disco al 100%?**
   * *Respuesta:* Hubo una acumulacion descontrolada de archivos WAL (mas de 800 segmentos de 16 MB cada uno) en el directorio `pg_wal` y en el subdirectorio de archivo.
4. **¿Por que se acumularon tantos archivos WAL?**
   * *Respuesta:* El parametro `checkpoint_timeout` estaba configurado en su valor por defecto de 30 minutos. Esto provoco que PostgreSQL demorara demasiado tiempo en completar checkpoints de forma rutinaria, manteniendo abiertos y activos los segmentos de WAL necesarios para la recuperacion ante fallos durante esos 30 minutos.
5. **¿Por que no se detecto esto antes de que causara la caida del sistema?**
   * *Respuesta:* No se habia configurado una alerta predictiva en Grafana/PMM para detectar un crecimiento acelerado del disco cuando sobrepasara el 75%, dejando al DBA sin margen de reaccion antes de llegar al 100%.

* **Causa Raiz Definitiva:** Parametro `checkpoint_timeout` inapropiado para carga OLTP en un volumen de disco pequeno (20 GB) sin alertas tempranas de capacidad del sistema de archivos.

---

## Impacto en Acuerdos de Nivel de Servicio (SLA)

| Metrica de SLA | Objetivo | Ocurrido | SLA Comprometido (SI/NO) |
|---|---|---|---|
| Disponibilidad Mensual | 99.90% (maximo 43.8 minutos de downtime) | 99.82% en el mes en curso | SI (Excedido por 33.2 minutos) |
| Tiempo de Respuesta (TTA) | < 15 minutos | 2 minutos 15 segundos | NO |
| Tiempo de Resolucion (TTR) | < 4 horas | 1 hora 17 minutos | NO |

---

## Analisis de Impacto en el Negocio

- **Usuarios Afectados:** Aproximadamente 4,500 sesiones activas en la aplicacion de e-commerce durante el periodo del incidente.
- **Transacciones Perdidas/Afectadas:** Se calcula una tasa de caida de checkout de 65 ordenes abortadas debido a la caida de la base de datos (con un promedio normal de 50 transacciones por hora en horario de baja actividad).
- **Impacto Financiero Estimado:**
  * 65 transacciones * $45 USD (ticket promedio del e-commerce) = **$2,925 USD** en perdidas directas de ventas durante la caida.
  * Costo estimado de operacion por resolucion de emergencia: **$350 USD**.
- **Impacto en Reputacion:** Bajo. Se presento en horario de baja demanda (madrugada domingo), aunque se recibieron 18 quejas a soporte al cliente por errores en el flujo de pagos.

---

## Acciones Correctivas (Aplicadas de inmediato)

| Accion | Responsable | Fecha de Completado | Estado |
|---|---|---|---|
| Limpieza segura de WALs antiguos con `pg_archivecleanup` | DBA On-Call | 2026-07-05 04:02 UTC | Completado |
| Re-arranque y validacion de recuperacion de crash | DBA On-Call | 2026-07-05 04:08 UTC | Completado |
| Ampliacion de volumen EBS AWS a 40 GB y redimension de XFS | DBA On-Call | 2026-07-05 04:25 UTC | Completado |
| Ajuste de `checkpoint_timeout = 5min` y `max_wal_size = 2GB` | DBA On-Call | 2026-07-05 04:45 UTC | Completado |

---

## Acciones Preventivas (Medidas a mediano/largo plazo)

| Accion Preventiva | Responsable | Fecha Limite | Prioridad | Estado |
|---|---|---|---|---|
| Configurar alertas en PMM cuando el disco supere 75% (aviso) y 85% (alerta critica en Slack) | Lead DBA | 2026-07-07 | Alta | Completado |
| Migrar el directorio `wal_archive` a un volumen EBS separado o bucket S3 directo para evitar que llene el disco principal | Cloud Architect | 2026-07-15 | Alta | Planificado |
| Implementar un script de purga automatica via pg_cron para comprobar la coherencia de archivos archivados | DBA Senior | 2026-07-10 | Media | Planificado |
| Auditoria mensual de parametros de performance en todos los servidores de base de datos | Lead DBA | Primer lunes de cada mes | Baja | Planificado |

---

## Lecciones Aprendidas

- **Que salio bien:**
  * El tiempo de deteccion y reaccion del DBA fue optimo (menos de 3 minutos tras la alerta).
  * La expansion del volumen EBS en caliente y la extension del filesystem XFS se completaron sin interrumpir las conexiones activas una vez que Postgres arranco.
- **Que salio mal:**
  * La configuracion inicial de PostgreSQL no fue revisada a fondo tras la instalacion manual en la EC2, dejando parametros de checkpoint en defaults no optimos.
  * El archivador de WAL escribia de forma local en el mismo disco duro de datos sin alertas predictivas.
- **Que mejorar:**
  * Asegurar de que la infraestructura este definida unicamente mediante Terraform para evitar desviaciones en los parametros de disco y configuracion basica del sistema operativo.
