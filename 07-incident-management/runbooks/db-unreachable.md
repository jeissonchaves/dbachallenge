# Runbook — Base de Datos Inaccesible (P1)

Este manual de operacion detalla el procedimiento estandar para diagnosticar, mitigar y resolver una caida total del servicio de base de datos PostgreSQL 16 en el servidor AWS EC2 de produccion.

---

## 1. Metadatos del Runbook

- **Severidad:** P1 - Critico (Negocio Detenido)
- **Tiempo de Respuesta Objetivo (TTA):** < 15 minutos
- **Tiempo de Resolucion Objetivo (TTR):** < 4 horas
- **Responsable:** DBA On-Call

---

## 2. Sintomas de Activacion

- El monitor Percona Monitoring and Management (PMM) envia alertas: `PostgreSQL instance is down`.
- Logs de la aplicacion de e-commerce muestran: `could not connect to server: Connection refused` en el puerto 5432.
- El servidor web devuelve errores HTTP 500 en las pasarelas de pago y checkouts.

---

## 3. Flujo de Diagnostico

El DBA debe ejecutar los comandos de diagnostico en el servidor EC2 (`32.194.43.50`) siguiendo este orden logico:

```mermaid
graph TD
    A["Alerta: Base de Datos Inaccesible"] --> B["1. Validar proceso PostgreSQL"]
    B --> C{"¿El proceso corre?"}
    C -->|"No"| D["2. Inspeccionar espacio en disco"]
    C -->|"Yes"| E["3. Validar red y firewall"]
    
    D --> F{"¿Disco al 100%?"}
    F -->|"Yes"| G["Causa: Disco Lleno (WAL/Logs)"]
    F -->|"No"| H["Causa: OOM Killer o crash logico"]
    
    E --> I{"¿Puerto 5432 abierto?"}
    I -->|"Yes"| J["Causa: Falla de autenticacion / SSL"]
    I -->|"No"| K["Causa: Bloqueo de Security Group o puerto cerrado"]
```

### 3.1 Comandos de Inspeccion en la EC2

```bash
# 1. Comprobar si el proceso del motor de base de datos esta en ejecucion
sudo systemctl status postgresql
# Alternativa nativa
pg_isready -h localhost -p 5432

# 2. Comprobar el uso de espacio en las particiones del sistema de archivos
df -h

# 3. Leer las ultimas 50 lineas del log de PostgreSQL para diagnosticar la causa de caida
sudo tail -n 50 /var/lib/pgsql/data/log/postgresql-*.log

# 4. Validar si el puerto 5432 esta escuchando conexiones activas
ss -tlnp | grep 5432
```

---

## 4. Procedimientos de Recuperacion por Causa Raiz

### Escenario A: Caida por disco lleno (WAL / Archivos temporales) — Causa del Incidente Real

Si `df -h` muestra el 100% de uso en la particion `/var/lib/pgsql` y los logs contienen el error `PANIC: could not write to file "pg_wal/...": No space left on device`:

#### Paso 1: Liberacion de espacio de emergencia
No intente borrar archivos dentro de `/var/lib/pgsql/data/pg_wal` manualmente con `rm`, esto corrompera la base de datos irreversiblemente. En su lugar, limpie de forma segura los archivos WAL que ya han sido archivados utilizando la herramienta nativa:

```bash
# Identificar el ultimo archivo WAL archivado con exito
cat /var/lib/pgsql/data/pg_wal/archive_status/*.ready | sort | tail -n 1

# Usar pg_archivecleanup para liberar espacio en el directorio de archivo local de forma segura
# (Reemplace el nombre del archivo por uno anterior al ultimo archivo sincronizado con exito)
pg_archivecleanup /var/lib/pgsql/wal_archive/ 0000000100000000000000A2
```

Si no se puede liberar suficiente espacio, mueva de forma temporal archivos de logs viejos a un directorio fuera de la particion de datos (e.g. `/tmp`):
```bash
sudo mv /var/lib/pgsql/data/log/postgresql-*.log /tmp/
```

#### Paso 2: Arrancar la base de datos y permitir Crash Recovery
Una vez liberado al menos 1 GB de espacio, proceda a arrancar PostgreSQL para que realice el recovery automatico:

```bash
sudo systemctl start postgresql
# Monitorear logs para asegurar que el proceso de recovery finalice con exito
sudo tail -f /var/lib/pgsql/data/log/postgresql-*.log
```

#### Paso 3: Expandir el volumen de almacenamiento EBS (Accion en Caliente)
Una vez restaurado el servicio basico, realice la expansion fisica del disco en AWS Console para prevenir caidas inmediatas:

1. Acceda a la consola de AWS → EC2 → Volumes.
2. Seleccione el volumen asociado a la instancia y haga clic en **Modify Volume**.
3. Cambie la capacidad de 20 GB a 40 GB y aplique el cambio.
4. Conectese de nuevo al host por SSH y expanda el sistema de archivos en caliente sin desmontar la particion:

```bash
# Comprobar que el kernel reconoce el nuevo tamano del dispositivo
lsblk

# Expandir el sistema de archivos XFS de la particion raiz (montada en /)
sudo xfs_growfs /
# O si fuera ext4: sudo resize2fs /dev/nvme0n1p1

# Validar el espacio disponible
df -h
```

#### Paso 4: Ajustar configuracion de checkpoints
Edite `/var/lib/pgsql/data/postgresql.conf` para evitar la acumulacion excesiva de WAL:
```ini
checkpoint_timeout = 5min   # Reduce el intervalo para reciclar WAL mas frecuentemente
max_wal_size = 2GB          # Establece un limite maximo para la acumulacion de WAL
```
Aplique los cambios sin reiniciar el motor:
```bash
sudo -u postgres psql -c "SELECT pg_reload_conf();"
```

---

### Escenario B: Caida del proceso por OOM Killer (Memoria Exhausta)

Si el log del sistema muestra `/var/log/messages` o `journalctl -xe` con mensajes como `Out of memory: Kill process (postgres)`:

1. Inicie PostgreSQL de inmediato:
   ```bash
   sudo systemctl start postgresql
   ```
2. Reduzca temporalmente los parametros de memoria en `postgresql.conf` si se realizaron cambios recientes:
   ```ini
   shared_buffers = 128MB  # En sistemas de 1 GB RAM, mantenga esto en maximo 25% (256 MB)
   work_mem = 4MB
   ```
3. Reinicie PostgreSQL para liberar buffers acumulados:
   ```bash
   sudo systemctl restart postgresql
   ```

---

### Escenario C: Puerto 5432 cerrado / Problemas de Red

Si Postgres esta en ejecucion pero las conexiones remotas fallan con `Timeout`:

1. Verifique si el servicio escucha en todas las interfaces en `postgresql.conf`:
   ```ini
   listen_addresses = '*'
   ```
2. Verifique las reglas en `pg_hba.conf` para el cliente IP remoto.
3. Revise el firewall local de la EC2:
   ```bash
   sudo firewall-cmd --list-all
   ```
4. Revise el AWS Security Group asociado en la consola AWS. Asegurese de que la regla de entrada de psql (puerto 5432) este habilitada para la IP de origen.

---

## 5. Comunicacion Durante el Incidente

Mantenga informados a los equipos tecnicos y stakeholders cada 15 minutos mediante este formato de mensaje en Slack (`#incidents-p1`):

> **[INCIDENTE P1 - ACTUALIZACION]**
> **Timestamp:** [Hora local]
> **Sintoma:** Base de datos `ecommerce` inaccesible.
> **Estado:** Diagnosticado caida de proceso por falta de espacio en disco (directorio WAL).
> **Acciones:** Liberando espacio de emergencia en disco para arrancar y realizar recuperacion. Expansion de volumen EBS en proceso.
> **ETA:** 15 minutos.
> **DBA On-Call:** [Tu Nombre]

---

## 6. Verificacion de Salud Post-Recuperacion

Ejecute estas consultas SQL desde DBeaver o psql para certificar que la base de datos esta en linea y estable:

```sql
-- 1. Validar que la base de datos no esta en modo de recuperacion
SELECT pg_is_in_recovery() AS is_recovery, current_timestamp;

-- 2. Consultar el estado de las conexiones activas y latencia
SELECT count(*), state FROM pg_stat_activity GROUP BY state;

-- 3. Confirmar que no hay indices marcados como invalidos tras la recuperacion abrupta
SELECT indexrelid::regclass AS index_name, indisvalid 
FROM pg_index 
WHERE NOT indisvalid;
```
