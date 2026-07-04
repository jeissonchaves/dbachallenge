# Sección 8 — Base de Datos en la Nube e Infraestructura Híbrida

Esta sección contiene la automatización de infraestructura como código (IaC), los manuales comparativos y de seguridad híbrida, y los scripts para la gestión de la base de datos administrada **AWS RDS PostgreSQL 16** (Punto 8).

---

## Índice de Archivos y Entregables

| Archivo / Carpeta | Tipo | Descripción |
|---|---|---|
| [terraform/](../terraform/) | Directorio | Plantillas de Terraform para aprovisionar la red y la instancia de RDS. |
| ├─ [main.tf](../terraform/main.tf) | Código IaC | Definición de VPC, subredes, grupos de seguridad, secretos y la RDS. |
| ├─ [variables.tf](../terraform/variables.tf) | Código IaC | Parámetros del entorno (región, CIDR, allowed IPs). |
| └─ [outputs.tf](../terraform/outputs.tf) | Código IaC | Valores de salida (endpoints, ARNs de Secrets Manager). |
| [docs/](./docs/) | Directorio | Guías conceptuales y metodológicas de arquitectura y seguridad. |
| ├─ [rds-vs-ec2.md](./docs/rds-vs-ec2.md) | Manual | Comparativa detallada: Base de datos On-Premise (EC2) vs. AWS RDS. |
| └─ [hybrid-security.md](./docs/hybrid-security.md) | Manual | Diseño de seguridad en entornos híbridos (red, cifrado, secretos). |
| [migration/](./migration/) | Directorio | Scripts y checklists para la migración de datos. |
| ├─ [pre_migration_checklist.md](./migration/pre_migration_checklist.md) | Checklist | Pasos metodológicos previos a iniciar la migración en producción. |
| └─ [ec2_to_rds_migration.sh](./migration/ec2_to_rds_migration.sh) | Script | Proceso automatizado de exportación e importación `pg_dump` -> `pg_restore`. |

---

## 1. Guía de Conexión a la RDS

Una vez desplegada la infraestructura mediante Terraform, los detalles de conexión estarán expuestos en los `outputs`. A continuación, se detalla la configuración estándar para DBeaver u otros clientes:

| Parámetro | Valor |
|---|---|
| **Host / Endpoint** | `<rds_address>` (Ejemplo: `dba-challenge-rds.xxxx.us-east-1.rds.amazonaws.com`) |
| **Puerto** | `5432` |
| **Base de Datos** | `ecommerce` |
| **Usuario Maestro** | `pgadmin` |
| **Contraseña** | Recuperar desde AWS Secrets Manager (Secreto: `dba-challenge-rds-credentials`) |
| **Cifrado SSL** | `Require` (Conexión SSL/TLS forzada por el Parameter Group) |

### Recuperar contraseña desde AWS CLI
```bash
aws secretsmanager get-secret-value --secret-id dba-challenge-rds-credentials --query SecretString --output text
```

---

## 2. Evidencias del Entorno Activo (Screenshots)

Una vez que aplique la plantilla de Terraform (`terraform apply`), capture y guarde las siguientes evidencias fotográficas en una carpeta `./screenshots/` dentro de esta sección (estas capturas demuestran el aprovisionamiento correcto y seguro):

* **Evidencia 8.1:** Consola de AWS RDS mostrando la instancia activa (`dba-challenge-rds`) y los detalles de almacenamiento gp3 con cifrado habilitado.

![Consola de RDS activa](./screenshots/01-rds-console-active.png)

* **Evidencia 8.2:** Configuración del Parameter Group customizado (`dba-pg16-custom-params`) detallando el parámetro `rds.force_ssl` activo.

![Parameter Group en AWS](./screenshots/02-parameter-group-config.png)

* **Evidencia 8.3:** Secreto en la consola de AWS Secrets Manager (`dba-challenge-rds-credentials`) conteniendo las credenciales y endpoint de conexión.

![Secrets Manager](./screenshots/03-secrets-manager-credentials.png)

* **Evidencia 8.4:** Panel de monitoreo básico de AWS CloudWatch mostrando métricas nativas de la RDS (CPU Utilization, Freeable Memory, Write IOPS).

![Métricas de CloudWatch](./screenshots/04-cloudwatch-metrics.png)


* **Evidencia 8.5:** Conexion remota desde pgadmin4.

![Métricas de CloudWatch](./screenshots/05-cremote-connection.png)
