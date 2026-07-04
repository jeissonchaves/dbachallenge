# Glosario de Términos DBA

Este glosario define los conceptos tecnicos, acronimos y herramientas de administracion de bases de datos utilizados a lo largo de este proyecto.

---

## Conceptos Core de PostgreSQL

### MVCC (Multi-Version Concurrency Control)
Metodo utilizado por PostgreSQL para garantizar la consistencia transaccional y la concurrencia sin bloquear los lectores. Cuando un registro se modifica (UPDATE) o elimina (DELETE), PostgreSQL mantiene multiples versiones fisicas del mismo en disco (tuplas muertas). Los lectores ven una "foto" consistente de los datos en su inicio de transaccion, evitando colisiones con los escritores.

### WAL (Write-Ahead Logging)
Protocolo estandar en sistemas de bases de datos relacionales que asegura que toda modificacion de datos en memoria (buffers) se registre de forma secuencial en un archivo log en disco (segmento WAL) antes de aplicarse a los archivos de datos principales. Esto garantiza la durabilidad ante fallos (Crash Recovery) y permite la replicacion fisica y la recuperacion en el tiempo (PITR).

### Autovacuum
Proceso en segundo plano de PostgreSQL que ejecuta de forma automatica tareas de limpieza (`VACUUM`) y actualizacion de estadisticas (`ANALYZE`). Su funcion principal es marcar el espacio ocupado por tuplas muertas como disponible para su reutilizacion y actualizar el catalogo de estadisticas del optimizador de consultas.

### Checkpoint
Operacion periodica en la que PostgreSQL escribe de forma sincronizada todas las paginas de datos modificadas en memoria RAM (dirty buffers) hacia los archivos de datos fisicos en disco, marcando un punto seguro de recuperacion. Una vez completado el checkpoint, los segmentos WAL creados antes de este punto pueden ser reciclados de forma segura.

### RLS (Row-Level Security)
Caracteristica de seguridad que permite definir politicas especificas a nivel de fila en las tablas para filtrar de forma dinamica los datos accesibles para un usuario en funcion de su rol, ubicacion geografica u otros atributos de contexto.

---

## Respaldos y Alta Disponibilidad

### PITR (Point-in-Time Recovery)
Procedimiento de recuperacion ante desastres que consiste en restaurar un respaldo fisico base completo (backup base) y posteriormente reproducir la secuencia de archivos de transacciones (WAL) archivados hasta llegar a un segundo exacto o identificador de transaccion especifico, permitiendo recuperar la base de datos a un punto previo a un fallo o error operacional.

### Streaming Replication
Mecanismo de replicacion fisica donde el nodo primario transmite de forma continua los registros WAL creados directamente al nodo secundario (standby) a traves de conexiones de red TCP, manteniendo una replica exacta de los archivos a nivel de bloques fisicos de datos.

### pgBackRest
Herramienta de codigo abierto avanzada y de nivel empresarial diseñada para automatizar y gestionar copias de seguridad fisicas (backups completos, incrementales y diferenciales) y restauracion en PostgreSQL. Soporta compresion, multithreading y archivado directo de WAL hacia almacenamiento local o buckets S3 de forma eficiente.

---

## Monitoreo, Observabilidad y Concurrencia

### PMM (Percona Monitoring and Management)
Plataforma de codigo abierto para monitorear y administrar el rendimiento de bases de datos. Utiliza agentes locales (`pmm-client`) para recopilar metricas del sistema operativo y del motor PostgreSQL y presentarlas en paneles visuales de Grafana.

### Deadlock (Bloqueo Mutuo)
Situacion de concurrencia donde dos o mas transacciones activas se bloquean mutuamente de forma circular, debido a que cada una de ellas intenta adquirir un lock exclusivo sobre un recurso que ya esta bloqueado por la otra. PostgreSQL detecta esta condicion de forma automatica y aborta una de las transacciones participantes para liberar el bloqueo.

### PgBouncer
Administrador de pools de conexiones (connection pooler) ligero para PostgreSQL. Permite reducir el overhead de creacion y destruccion de procesos de conexion TCP en el motor de base de datos, enrutando multiples clientes de la aplicacion a traves de un pool reducido de conexiones reales a la base de datos.
