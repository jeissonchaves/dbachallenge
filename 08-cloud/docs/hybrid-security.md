# Diseño de Seguridad en Entornos Híbridos de Base de Datos

Este documento define la arquitectura y las buenas practicas de seguridad implementadas para proteger y gestionar el acceso a la base de datos en la nube (AWS RDS PostgreSQL 16) cuando coexiste con aplicaciones y entornos locales (on-premise).

---

## 1. Controles de Red y Conectividad Segura

En un entorno hibrido, el trafico de base de datos nunca debe transitar expuesto a la red publica de internet. Se definen tres capas de seguridad de red en orden de prioridad:

```
[Entorno On-Premise / Servidores Locales]
                 │
                 │ (Canal Cifrado: IPSec VPN o AWS Direct Connect)
                 ▼
          [VPC AWS] 
                 │
         [Security Group (Inbound Port 5432 - Restringido)]
                 │
                 ▼
[AWS RDS PostgreSQL (Subnets Privadas)]
```

### 1.1 Opciones de Conectividad Segura
- **AWS Site-to-Site VPN:** Canal de conexion cifrado mediante tuneles IPSec sobre internet. Es una solucion economica y adecuada para cargas de trabajo con latencia moderada.
- **AWS Direct Connect:** Enlace fisico dedicado y privado entre el centro de datos local (on-premise) y la infraestructura de AWS. Proporciona ancho de banda constante y latencia predecible, ideal para replicacion de bases de datos.
- **VPC Peering o Transit Gateway:** Si se conectan multiples VPCs en la nube, se configuran peering privados para asegurar que el trafico no salga de la red troncal de AWS.

### 1.2 Reglas de Security Group (Firewall Virtual)
Por defecto, la instancia RDS no debe tener direccion IP publica. En el Security Group (`aws_security_group.db_sg`), el acceso al puerto `5432` debe restringirse exclusivamente a las direcciones IP internas de la VPN local o de la subred de servidores de aplicacion, denegando todo trafico restante (`0.0.0.0/0` se utiliza solo en ambientes de sandbox para evaluacion temporal).

---

## 2. Cifrado de Datos

### 2.1 Cifrado en Transito (SSL/TLS)
Para proteger las credenciales y los payloads de las consultas contra ataques de interceptacion en la red (Man-in-the-Middle), se exige cifrado de transporte:
- Se fuerza la conexion cifrada en el Parameter Group de RDS mediante el parametro:
  ```ini
  rds.force_ssl = 1
  ```
- Todos los clientes deben descargar la cadena de certificados de la Autoridad de Certificacion (CA) global de AWS RDS e incluirla en su cadena de conexion (e.g. configurando `sslmode=verify-full` y `sslrootcert=global-bundle.pem`).

### 2.2 Cifrado en Reposo (Encryption at Rest)
El cifrado en reposo protege los datos almacenados en los discos fisicos de AWS contra acceso no autorizado en el centro de datos.
- En la plantilla de Terraform, se habilita el parametro de cifrado en la instancia RDS:
  ```hcl
  storage_encrypted = true
  ```
- AWS RDS cifra de forma automatica el storage (volumenes gp3), los backups de sistema (snapshots), los archivos de log de PostgreSQL y las replicas de lectura utilizando claves administradas a traves de **AWS Key Management Service (KMS)** (clave por defecto `aws/rds` o clave customizada del cliente).

---

## 3. Gestion de Credenciales y Rotacion Segura

La gestion de credenciales en produccion evita el uso de contraseñas estaticas grabadas en codigo fuente o archivos de configuracion locales.

### 3.1 Integracion con AWS Secrets Manager
En lugar de aprovisionar contraseñas manuales, Terraform genera una contraseña dinamica segura (`random_password`) y la almacena en un secreto en AWS Secrets Manager:
- **Secreto Creado:** `dba-challenge-rds-credentials`
- **Valores Almacenados (JSON):** host (endpoint de la RDS), puerto (5432), base de datos (`ecommerce`), usuario (`pgadmin`) y la contraseña generada.

### 3.2 Rotacion Automatica de Secretos
Para cumplir con politicas de compliance corporativo, se configura una funcion lambda de rotacion automatica asociada al secreto de AWS Secrets Manager:
- **Frecuencia:** Cada 30 dias de manera predeterminada.
- **Mecanismo:** La funcion Lambda de AWS realiza una rotacion en dos pasos (creacion de contraseña temporal, validacion de conexion a Postgres, actualizacion de contraseña maestra en el motor y almacenamiento final como version activa del secreto).
- **Consumo desde la Aplicacion:** Los microservices de la aplicacion e-commerce no conocen la contraseña real; en su lugar, consultan el endpoint de Secrets Manager al iniciar el servicio (o cachean el secreto durante unas horas) utilizando roles IAM temporales de AWS (sin llaves de acceso estaticas).
