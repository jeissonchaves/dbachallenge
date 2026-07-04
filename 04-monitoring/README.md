# Sección 4 - Monitoreo y Observabilidad

Esta sección contiene los detalles de configuración, el catálogo de métricas, las reglas de alertas y los registros de resolución de problemas correspondientes a la Sección 4 de la Evaluación Técnica DBA.

---

## Índice de Requisitos y Entregables

| Requisito | Tipo | Ubicación del Entregable |
|-----------|------|--------------------------|
| 1. Configuración de Percona Monitoring and Management (PMM) | Configuración + Guía | Config: [docker-compose.yml](./docker-compose.yml) <br> Detalles del túnel SSH: [troubleshooting_log.md](./troubleshooting_log.md#3-ssh-reverse-tunnel-setup-runbook) |
| 2. Catálogo de 7 Métricas Clave de Base de Datos | Documentación | Métricas: [Ver Punto 2 a continuación](#punto-2---catálogo-de-7-métricas-clave-de-base-de-datos) |
| 3. Alertas en Slack para Consultas Bloqueadas (>30s) y Disco (>80%) | Reglas de Alerta + Evidencias | Detalles de integración: [Ver Punto 3 a continuación](#punto-3---integración-de-alertas-en-slack) |
| 4. Análisis de Logs y Herramientas de Diagnóstico Forense | Teórico | Análisis: [Ver Punto 4 a continuación](#punto-4---análisis-de-logs-y-diagnóstico-forense) |
| 5. Respuesta Automatizada a Picos de Carga en Base de Datos | Teórico | Autorremediación: [Ver Punto 5 a continuación](#punto-5---respuesta-automatizada-a-picos-de-carga-en-base-de-datos) |

---

## Punto 1 - Configuración de Percona Monitoring and Management (PMM)

Para evitar el agotamiento de recursos en el servidor de base de datos (EC2 t2.micro, 1 GB de RAM), se desplegó una arquitectura de monitoreo híbrida:
1. **PMM Server (Local):** Desplegado localmente mediante Docker, usando un archivo unificado [docker-compose.yml](./docker-compose.yml) que empaqueta tanto PMM Server como el daemon de Cloudflare Tunnel.
2. **Cloudflare Tunnel (`cloudflared`):** Expone de forma segura la interfaz web del PMM Server local a una URL HTTPS pública para acceso del evaluador.
3. **PMM Client (`pmm2-client`):** Instalado en la instancia EC2 remota, con parches de compatibilidad para Amazon Linux 2023.
4. **Túnel SSH Inverso:** El cliente transmite métricas de forma segura a `127.0.0.1:8443` en la EC2, el cual se redirige al PMM Server local a través del túnel SSH, evitando los bloqueos de gRPC de Cloudflare.

### 1.1 Gestión del Stack de Monitoreo Local

```bash
# Iniciar el Stack de Monitoreo
cd /home/jchaves/Documents/Github/pruebas-tecnicas/dbachallenge/04-monitoring/
docker-compose up -d

# Obtener la URL pública del túnel para el evaluador
docker logs pmm-tunnel 2>&1 | grep -o -E 'https://[a-zA-Z0-9-]*\.trycloudflare\.com' | head -n 1

# Detener el Stack de Monitoreo
docker-compose down
```

---

## Punto 2 - Catálogo de 7 Métricas Clave de Base de Datos

### 2.1 Utilización de CPU (`node_cpu_utilization`)
* **Umbral de Advertencia:** > 75% durante 5 minutos
* **Umbral Crítico:** > 90% durante 2 minutos
* **Justificación:** Un uso elevado de CPU indica compilación intensiva de consultas, ausencia de índices que fuerza operaciones de ordenamiento en memoria, o alta concurrencia de clientes.

### 2.2 Utilización de Memoria (`node_memory_utilization`)
* **Umbral de Advertencia:** > 80%
* **Umbral Crítico:** > 95%
* **Justificación:** Un uso elevado de RAM arriesga activar el mecanismo Out-Of-Memory (OOM) Killer del sistema operativo, el cual termina el proceso `postgres` de forma abrupta sin posibilidad de recuperación controlada.

### 2.3 Utilización de Espacio en Disco (`node_disk_space_utilization`)
* **Umbral de Advertencia:** > 75%
* **Umbral Crítico:** > 90%
* **Justificación:** Agotar el espacio en disco impide que PostgreSQL escriba segmentos WAL, lo que provoca que la base de datos se bloquee y entre en modo de recuperación.

### 2.4 Conexiones Activas (`pg_stat_activity_connections`)
* **Umbral de Advertencia:** > 70% de `max_connections`
* **Umbral Crítico:** > 90% de `max_connections`
* **Justificación:** Superar el límite de conexiones rechaza nuevas solicitudes de la aplicación. Este escenario indica problemas de agrupación de conexiones (connection pooling). La solución recomendada para la saturación de conexiones es desplegar PgBouncer (connection pooler) en modo transaccional (`transaction` mode), el cual permite que miles de hilos de aplicación compartan un pool reducido de conexiones reales a la base de datos, eliminando la contención sin necesidad de incrementar `max_connections`.

### 2.5 Duración de Bloqueo de Consultas (`pg_blocked_queries_seconds`)
* **Umbral de Advertencia:** > 15 segundos
* **Umbral Crítico:** > 30 segundos
* **Justificación:** Los bloqueos de larga duración impiden escrituras en la aplicación, degradan el rendimiento de las transacciones y saturan los procesos backend. Un umbral crítico de 30 segundos es razonable para cargas de trabajo OLTP. Para cargas de trabajo de tipo batch o ETL, donde las transacciones pueden operar legítimamente por minutos, este umbral debe ajustarse (por ejemplo, a 5-10 minutos) para evitar falsos positivos y alertas innecesarias.

### 2.6 Retraso de Replicación (`pg_replication_lag_seconds`)
* **Umbral de Advertencia:** > 10 segundos
* **Umbral Crítico:** > 60 segundos
* **Justificación:** Crítico para la Alta Disponibilidad. Un retraso elevado indica un cuello de botella en la red o cargas de escritura intensas en el nodo primario.

### 2.7 Tasa de Deadlocks en la Base de Datos (`pg_stat_database_deadlocks`)
* **Umbral de Advertencia:** > 1 deadlock/seg
* **Umbral Crítico:** > 5 deadlocks/seg
* **Justificación:** Los deadlocks indican errores de diseño en la concurrencia de la aplicación, donde las transacciones adquieren bloqueos en órdenes conflictivos entre sí.

---

## Punto 3 - Integración de Alertas en Slack

Las alertas en Slack fueron configuradas en el motor de alertas Grafana Alerting de PMM.

### 3.1 Detalles de Configuración
* **Receptor:** Se creó un Contact Point de Slack denominado `slack-alerts` mediante un Incoming Webhook.
* **Enrutamiento:** Se estableció el contact point `slack-alerts` como receptor predeterminado en el árbol raíz de la Política de Notificaciones de Grafana.

### 3.2 Reglas de Alerta Configuradas
1. **Regla 1 (Conexiones Activas):**
   * PromQL: `pg_stat_database_numbackends{datname="ecommerce"}`
   * Condición: `WHEN last() OF A IS ABOVE 1`
2. **Regla 2 (Consulta PostgreSQL Bloqueada > 30s):**
   * PromQL: `pg_stat_activity_max_state_duration{state="active"}`
   * Condición: `WHEN last() OF A IS ABOVE 30`

### 3.3 Evidencias de Monitoreo y Observabilidad

![Inventario de PMM mostrando el servicio PostgreSQL registrado](./screenshots/01-pmm-inventory.png)

![Dashboard de PMM - Métricas del Sistema Operativo Host](./screenshots/02-pmm-dashboard-os.png)

![Dashboard de PMM - Métricas de PostgreSQL](./screenshots/03-pmm-dashboard-postgres.png)

![Configuración del contact point Slack en Grafana Alertmanager](./screenshots/04-grafana-active-alerts.png)

![Canal de Slack recibiendo la notificación de alerta activa](./screenshots/05-slack-alert-delivered.png)

---

## Punto 4 - Análisis de Logs y Diagnóstico Forense

### 4.1 pg_stat_statements
La extensión `pg_stat_statements` está habilitada en `postgresql.conf`.
* **Función:** Registra estadísticas de ejecución de todas las sentencias SQL ejecutadas en el servidor.
* **Valor Forense:** Permite al DBA identificar qué sentencias SQL se ejecutan con mayor frecuencia, consumen el mayor tiempo total de ejecución, o presentan el mayor uso de buffers de lectura/escritura en disco.

### 4.2 pgBadger (Analizador de Logs)
pgBadger es un analizador de logs de PostgreSQL de alto rendimiento.
* **Función:** Parsea los archivos de log del motor PostgreSQL y genera un reporte HTML detallado con gráficos.
* **Valor Forense:** Reporta consultas lentas, tamaño de creación de archivos temporales (desbordamiento de ordenamiento en memoria), esperas por bloqueos, picos de conexiones, actividad de autovacuum y frecuencia de checkpoints. No introduce ninguna sobrecarga en producción porque procesa los archivos de log de forma diferida (offline).

---

## Punto 5 - Respuesta Automatizada a Picos de Carga en Base de Datos

### 5.1 Arquitectura de Remediación

```
Prometheus / CloudWatch / Zabbix --> Alertmanager --> Python Automation Engine --> Automatic Remediation Actions
```

Las decisiones de remediación se toman monitoreando: utilización de CPU, uso de memoria, tasas de I/O en disco, conteo de conexiones activas, conteo de sesiones bloqueadas, duración de ejecución de consultas, tasa de crecimiento del WAL, retraso de replicación y tiempo promedio de respuesta de consultas.

### 5.2 Acciones Ejecutadas Automáticamente (Sin intervención manual)

1. **Cancelación de Consultas Bloqueantes de Larga Duración:** Disparador: bloqueo > 15 min. Se ejecuta `pg_cancel_backend(pid)` y, si no responde, `pg_terminate_backend(pid)`. Los filtros de seguridad excluyen las sesiones de DBA, replicación y mantenimiento.
2. **Cancelación de Consultas que Saturan Recursos:** Mediante umbrales de `pg_stat_activity` y `pg_stat_statements`.
3. **Disparadores Selectivos de Autovacuum/Vacuum:** Disparador: >20% de tuplas muertas en tablas calientes. Se ejecuta `VACUUM ANALYZE table_name;`. No se automatiza nunca `VACUUM FULL` (adquiere bloqueo exclusivo de tabla).
4. **Ajuste Dinámico de Parámetros de Configuración:** Disparador: desbordamiento de archivos temporales de trabajo. Se ejecuta:
   ```sql
   ALTER SYSTEM SET work_mem = '64MB';
   SELECT pg_reload_conf();
   ```
5. **Limitación de Conexiones y Gestión del Pool:** Disparador: conexiones cerca de la capacidad máxima. Se ajustan los límites de PgBouncer y se enrutan las lecturas hacia réplicas.
6. **Aceleración de Frecuencias de Mantenimiento:** Se ajustan `autovacuum_vacuum_cost_limit` y `autovacuum_naptime` de forma dinámica.

### 5.3 Acciones que Requieren Aprobación Humana
1. Reiniciar el servicio PostgreSQL (termina todas las transacciones en curso).
2. Ejecutar un `VACUUM FULL` (bloqueo exclusivo de tabla).
3. Reindexar bases de datos o tablas de gran tamaño (alto consumo de CPU/I/O).
4. Modificar parámetros estáticos del motor (requieren reinicio: `shared_buffers`, `max_connections`, `wal_level`).
5. Terminación masiva de sesiones / Cierre de todas las conexiones.

### 5.4 Stack de Orquestación de Automatización
* Métricas: Prometheus + Alertmanager
* Visualización: Dashboards de Grafana
* Motor de Ejecución: Scripts Python mediante Webhooks
* Programación de Tareas: Cron / Rundeck / Airflow
* Metadatos Forenses: `pg_stat_activity`, `pg_locks`, `pg_stat_statements`
* Gestión de Conexiones: PgBouncer

### 5.5 Flujo de Decisión de Respuesta Automatizada

```mermaid
graph TD
    A["CPU utilization > 90%"] --> B["Search active queries in pg_stat_activity"]
    B --> C{"Lock duration > 15 minutes?"}
    C -->|"Yes"| D["Execute pg_cancel_backend"]
    D --> E{"Query responded?"}
    E -->|"No"| F["Execute pg_terminate_backend"]
    E -->|"Yes"| G["Notify developer team with query fingerprint"]
    C -->|"No"| H{"Temp files > threshold?"}
    H -->|"Yes"| I["ALTER SYSTEM SET work_mem and pg_reload_conf"]
    H -->|"No"| J{"Dead tuple ratio > 20%?"}
    J -->|"Yes"| K["Execute VACUUM ANALYZE on affected table"]
    J -->|"No"| L["Escalate to DBA for manual review"]
    F --> G
    I --> G
    K --> G
```
