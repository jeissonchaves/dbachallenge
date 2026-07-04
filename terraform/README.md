# Terraform — Infraestructura como Codigo (IaC) para AWS RDS

Este directorio contiene la configuracion de Terraform para aprovisionar de forma automatica y reproducible la base de datos administrada AWS RDS PostgreSQL y su entorno de red asociado (Punto 8).

Siguiendo las instrucciones del requerimiento, esta plantilla **excluye** cualquier aprovisionamiento de maquinas virtuales EC2 y se enfoca unicamente en la base de datos administrada y los recursos de red minimos y necesarios para garantizar su conectividad segura.

---

## Estructura del Directorio

```
terraform/
├── README.md              # Este archivo (manual de uso y explicacion de componentes)
├── main.tf                # Codigo de aprovisionamiento de red, seguridad, secretos y RDS
├── variables.tf           # Parametrizacion del entorno (region, CIDR, tipos de instancia)
└── outputs.tf             # Exposicion de endpoints y ARNs de conexion
```

---

## Explicacion de Componentes e Infraestructura Provisionada

La plantilla en `main.tf` despliega los siguientes recursos en la nube de AWS:

### 1. Capa de Red (Network Topology)
- **VPC (`aws_vpc`):** Red virtual aislada con el bloque CIDR `10.0.0.0/16`.
- **Subnets (`aws_subnet`):** Dos subredes publicas en zonas de disponibilidad (AZ) diferentes (`us-east-1a` y `us-east-1b`) para cumplir con la arquitectura de alta disponibilidad y el requisito minimo de RDS de tener subredes en al menos dos zonas.
- **Internet Gateway (`aws_internet_gateway`):** Permite la salida e ingreso de trafico desde internet hacia la base de datos para la evaluacion del entorno.
- **Route Table (`aws_route_table`):** Enruta el trafico externo (`0.0.0.0/0`) a traves del Internet Gateway.
- **Subnet Group (`aws_db_subnet_group`):** Agrupa las subredes creadas para indicarle a RDS donde ubicar las interfaces de red de la base de datos.

### 2. Capa de Seguridad y Acceso
- **Security Group (`aws_security_group`):** Actua como un firewall virtual a nivel de instancia. Permite el trafico de entrada únicamente en el puerto `5432` (PostgreSQL) restringido por defecto a las IPs permitidas definidas en las variables (`allowed_cidr_blocks`), y permite toda la salida para sincronizaciones de red.

### 3. Configuracion de Base de Datos
- **Parameter Group (`aws_db_parameter_group`):** Grupo de parametros customizado para optimizar y auditar PostgreSQL 16:
  - `log_connections = 1` y `log_disconnections = 1` para auditoria de conexiones.
  - `log_min_duration_statement = 1000` para loguear de forma automatica consultas lentas que superen 1 segundo.
  - `rds.force_ssl = 1` para forzar a todos los clientes a establecer conexiones cifradas SSL/TLS sin excepcion.
- **DB Instance (`aws_db_instance`):** Instancia de base de datos administrada PostgreSQL 16, tamano `db.t3.micro` (1 vCPU, 1 GB RAM, compatible con AWS Free Tier), con 20 GB de almacenamiento gp3 cifrado en reposo y escalado automatico habilitado hasta 100 GB. Backups automaticos diarios habilitados con retencion de 7 dias.

### 4. Gestion de Credenciales Segura
- **Secrets Manager (`aws_secretsmanager_secret`):** Almacena las credenciales maestras de la RDS. Evita exponer la contraseña en texto plano en los outputs o archivos de estado.
- **Random Password (`random_password`):** Genera de forma automatica una contraseña segura de 16 caracteres que se inyecta dinamicamente en la base de datos y en el secreto de Secrets Manager.

---

## Instrucciones de Uso y Despliegue

### Requisitos Previos
1. Tener instalado Terraform (version >= 1.7).
2. Tener configuradas las credenciales de AWS CLI (`aws configure`) con permisos de Administrador o permisos especificos para crear recursos de red y RDS.

### Comandos de Ejecucion

```bash
# 1. Inicializar el directorio y descargar los providers necesarios (AWS)
terraform init

# 2. Validar que la sintaxis de las plantillas sea correcta
terraform validate

# 3. Generar y revisar el plan de ejecucion (muestra los 15 recursos a crear)
terraform plan -out=tfplan

# 4. Aplicar el plan para desplegar los recursos en AWS
terraform apply tfplan

# 5. Obtener los outputs de conexion una vez finalizado el proceso
terraform output
```

Una vez que completes la evaluacion, destruye la infraestructura para evitar costos innecesarios:
```bash
terraform destroy
```

---

## Variables Principales Parametrizables

Para cambiar el comportamiento del despliegue sin modificar el codigo base, edite el archivo `terraform.tfvars` (cree uno nuevo si no existe) o paselas por linea de comandos:

| Variable | Default | Descripcion |
|---|---|---|
| `aws_region` | `us-east-1` | Region de AWS donde se creara la infraestructura. |
| `db_name` | `ecommerce` | Nombre de la base de datos inicial a crear. |
| `db_username` | `pgadmin` | Nombre del usuario maestro administrador. |
| `allowed_cidr_blocks` | `["0.0.0.0/0"]` | IPs permitidas para conectarse a la RDS. Por seguridad, reemplace con su IP especifica (e.g. `["181.x.x.x/32"]`). |
