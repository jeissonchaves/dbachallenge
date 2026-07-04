# Lista de Chequeo Pre-Migración (EC2 -> AWS RDS)

Este checklist detalla los requisitos previos y validaciones obligatorias que el equipo de DBAs y DevOps debe completar antes de iniciar el proceso de migracion de datos en el entorno de produccion.

---

## 1. Planeación y Coordinación

- [ ] **Definir la Ventana de Mantenimiento:** Establecer la fecha y hora de menor transaccionalidad (e.g., Domingo 02:00 AM - 05:00 AM) y notificar a los stakeholders con un minimo de 48 horas de anticipacion.
- [ ] **Calcular el Downtime Estimado:** Estimar el tiempo necesario para la extraccion, transmision, restauracion y validacion (para un dataset de ~99K filas de e-commerce, el proceso toma menos de 10 minutos, pero se recomienda reservar 1 hora de ventana oficial).
- [ ] **Congelamiento de Codigo (Code Freeze):** Restringir nuevos despliegues DDL o de aplicacion desde 24 horas antes del proceso.
- [ ] **Establecer Roles y Responsabilidades:** Asignar DBA principal para la ejecucion, un validador QA de la aplicacion y un lider de incidentes de guardia.

---

## 2. Validaciones Técnicas y de Red

- [ ] **Compatibilidad de Versiones:** Confirmar que la version destino en AWS RDS es compatible con la de origen (origen: PostgreSQL 16.x, destino: PostgreSQL 16.x).
- [ ] **Conectividad de Red:** Validar que la maquina que ejecuta la migracion (o el host EC2 de origen) tiene acceso saliente hacia el puerto 5432 de la RDS mediante la validacion del Security Group.
- [ ] **Credenciales de Destino:** Confirmar los endpoints, usuarios y contraseñas de la RDS destino. Obtener las credenciales directamente de AWS Secrets Manager.
- [ ] **Extensiones Habilitadas:** Verificar que todas las extensiones activas en la base de datos de origen (`pg_stat_statements`, `pgaudit`) esten disponibles y habilitadas en el Parameter Group de la RDS destino.

---

## 3. Preparación de Datos y Backups

- [ ] **Backup de Seguridad (Rollback Point):** Tomar un backup base fisico completo del EC2 de origen mediante `backup.py` inmediatamente antes del corte.
- [ ] **Detener Escrituras de Aplicacion:** Detener los servicios de checkout y frontend para congelar los datos y evitar transacciones huerfanas durante la extraccion.
- [ ] **Validar Conexiones Activas:** Ejecutar `SELECT count(*) FROM pg_stat_activity WHERE state != 'idle'` en origen para asegurar que no hay procesos escribiendo.

---

## 4. Plan de Rollback (Plan de Contingencia)

Si la restauracion en la RDS falla o se identifican errores de integridad insalvables durante la validacion:
1. Descartar el intento de migracion en la RDS.
2. Iniciar nuevamente los servicios de aplicacion apuntando al host de base de datos origen (EC2 principal).
3. Levantar el estado de mantenimiento y documentar el fallo para analisis posterior.
4. Tiempo maximo permitido para toma de decision de rollback: 30 minutos antes de expirar la ventana de mantenimiento.
