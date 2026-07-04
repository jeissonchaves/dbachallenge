# Guia de Onboarding para Nuevos DBAs

¡Bienvenido al equipo de Ingenieria de Datos de Lite Thinking! Este manual tiene como objetivo guiarte en el proceso de configuracion de tu entorno local, comprender la arquitectura del sistema y obtener accesos seguros para administrar nuestras bases de datos de produccion y desarrollo.

---

## 1. Descripcion de la Arquitectura del Sistema

Administramos una infraestructura hibrida optimizada para eficiencia y costos:
- **Entorno de Desarrollo / Pruebas:** Instancia autogestionada de PostgreSQL 16 en una maquina virtual **AWS EC2** (`32.194.43.50`). Aqui se compilan herramientas experimentales (como `pgAudit` desde fuentes) y se realizan simulaciones de desastres.
- **Entorno de Produccion (Nube):** Instancia administrada **AWS RDS PostgreSQL 16** con alta disponibilidad (Multi-AZ), escalado automatico de almacenamiento gp3 y cifrado en reposo mediante KMS.
- **Monitoreo:** Servidor Percona Monitoring and Management (PMM) centralizado en Docker que recopila metricas de performance a traves de agentes locales y tuneles SSH.

---

## 2. Configuracion de Accesos y Llaves SSH

Para realizar tareas administrativas en la EC2, debes solicitar tu llave privada SSH (`.pem`) al equipo de seguridad.

### 2.1 Conexion SSH al host EC2
```bash
# Cambiar permisos de la llave privada para seguridad
chmod 400 ~/Downloads/dba-challenge-key.pem

# Conectarse via terminal
ssh -i ~/Downloads/dba-challenge-key.pem ec2-user@32.194.43.50
```

### 2.2 Politica de Control de Accesos a Base de Datos
- **Nunca compartas contraseñas en texto plano ni las commitees a Git.**
- Las credenciales de produccion se gestionan exclusivamente a traves de **AWS Secrets Manager**.
- Para obtener la contraseña maestra actual del entorno de produccion, ejecuta desde tu terminal local con tu rol IAM asignado:
  ```bash
  aws secretsmanager get-secret-value --secret-id dba-challenge-rds-credentials --query SecretString --output text
  ```

---

## 3. Acceso a Consolas de Monitoreo (PMM)

Las metricas del motor de base de datos se centralizan en nuestro panel de Grafana. Debido a que el servidor de monitoreo corre de forma local para ahorrar recursos, se expone de forma segura a traves de un tunel de Cloudflare.

1. Solicita la URL del tunel activa al DBA de guardia actual, o consulta los logs del stack local si estas en tu maquina de desarrollo:
   ```bash
   docker logs pmm-tunnel 2>&1 | grep -o -E 'https://[a-zA-Z0-9-]*\.trycloudflare\.com' | head -n 1
   ```
2. Credenciales de acceso de lectura por defecto:
   - **Usuario:** `admin`
   - **Contraseña:** `admin`

---

## 4. Estructura de Runbooks y Resolucion de Incidentes

Ante cualquier evento o caida del servicio fuera de horario (On-Call), dirígete de inmediato a los runbooks oficiales que se encuentran en el repositorio Git bajo la ruta:
`/07-incident-management/runbooks/`

Los runbooks principales con los que debes familiarizarte en tu primera semana son:
- **`db-unreachable.md`**: Protocolo ante caidas totales del servicio (e.g. disco lleno por WAL).
- **`deadlock-resolution.md`**: Analisis del grafo de bloqueos y cancelacion segura de queries.
- **`connection-exhaustion.md`**: Mitigacion de saturacion de conexiones y configuracion de PgBouncer.

---

## 5. Canales de Notificacion y Matriz de Escalacion

Si no logras solucionar un incidente P1 en los primeros 30 minutos utilizando los runbooks provistos, debes activar la cadena de escalacion.

1. **Slack:** Publicar status detallado en el canal `#incidents-p1`.
2. **PagerDuty:** Escalar el incidente en la plataforma al DBA Senior L2.
3. **CTO / VP:** Si la afectacion persiste por mas de 2 horas sin solucion clara, notifica al CTO via llamada telefonica directa para coordinar la comunicacion corporativa de incidentes.
