# Diagrama de Arquitectura Híbrida y Topología de Red

Este documento describe el diseño de la topología de red híbrida y el flujo de comunicaciones desplegado para la realización de las pruebas del DBA Challenge, conectando el entorno local, los servicios de monitoreo y las bases de datos administradas en AWS.

---

## 1. Topología Física y Lógica (Mermaid)

El siguiente diagrama detalla cómo se comunican las herramientas locales, el servidor PMM en Docker, la instancia EC2 de desarrollo y la base de datos AWS RDS de producción:

```mermaid
graph TD
    subgraph "1. ENTORNO LOCAL (DBA Workstation)"
        A["Cliente DBA (DBeaver / psql)"]
        subgraph "Stack Docker Compose"
            B["PMM Server (Puerto 80/443)"]
            C["Cloudflare Tunnel Client (cloudflared)"]
        end
    end

    subgraph "Cloudflare Edge"
        D["https://*.trycloudflare.com (Acceso Seguro HTTPS)"]
    end

    subgraph "2. AWS CLOUD (VPC: 10.0.0.0/16)"
        subgraph "VPC Security Group (Puerto 5432)"
            E["EC2 Instance (Amazon Linux 2023)<br>IP: 32.194.43.50 (PostgreSQL 16 Dev)"]
            F["AWS RDS Instance (PostgreSQL 16 Prod)<br>Cifrado en reposo (KMS)"]
        end
        G["AWS Secrets Manager<br>(Credenciales maestras de RDS)"]
    end

    %% Relaciones de Conexión
    A -->|"Conexión SQL (SSL Require)"| E
    A -->|"Conexión SQL (SSL Require)"| F
    
    %% Flujo de Túnel Cloudflare para PMM
    C -->|Establece túnel saliente| D
    D -->|Evaluador accede via HTTPS| B
    
    %% Túnel SSH Reverso para Monitoreo
    E -->|Canal seguro SSH Port Forwarding| B
    E -->|Streaming de Métricas (Port 8443)| B

    %% Integración RDS y Secrets
    F -.->|Verifica credenciales| G
    A -.->|Consulta contraseña via CLI| G
```

---

## 2. Flujo de Comunicaciones y Componentes Clave

### 2.1 Conexión del Cliente (DBeaver / psql)
- El DBA se conecta directamente a la instancia EC2 (`32.194.43.50`) y a la instancia RDS de producción a través del puerto `5432` utilizando conexiones de red cifradas obligatorias via SSL/TLS v1.3.
- Las credenciales de la RDS no están expuestas en texto plano; el cliente las consulta dinámicamente desde la API de **AWS Secrets Manager** utilizando el rol de AWS CLI local configurado.

### 2.2 Redirección de Métricas de Monitoreo (PMM Server)
- El **PMM Server** se ejecuta localmente dentro de un contenedor Docker en el host del candidato para no consumir la memoria limitada de la máquina virtual EC2 de desarrollo (t2.micro con 1 GB RAM).
- El agente **PMM Client** instalado en la EC2 extrae las métricas del sistema operativo y de la base de datos PostgreSQL, y las transmite a través de un **túnel SSH reverso** (mapeando el puerto `8443` del host local al puerto local de la EC2). Esto permite evadir las restricciones de firewall y bloqueos de red gRPC de Cloudflare.

### 2.3 Exposición del Panel PMM (Cloudflare Tunnel)
- El contenedor `cloudflared` local establece una conexión segura saliente contra los servidores perimetrales de Cloudflare (Cloudflare Edge).
- Cloudflare genera una URL pública con certificado HTTPS seguro (e.g. `https://xxx.trycloudflare.com`) de forma dinámica, la cual expone la consola web de Grafana/PMM al evaluador de la prueba sin necesidad de abrir puertos en el router del candidato ni configurar DNS dinámicos.
