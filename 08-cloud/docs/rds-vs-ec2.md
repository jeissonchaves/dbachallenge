# Comparativa Teórica: On-Premise (o EC2 Self-Managed) vs. AWS RDS

Esta guia analiza en profundidad las ventajas, limitaciones, consideraciones de costo, control y disponibilidad al comparar una base de datos PostgreSQL autogestionada (en maquinas virtuales EC2 o servidores fisicos on-premise) contra el servicio administrado AWS RDS.

---

## 1. Cuadro Comparativo Detallado

| Criterio | EC2 / On-Premise (Self-Managed) | AWS RDS (Managed Service) |
|---|---|---|
| **Control del Sistema Operativo** | **Total:** Acceso root al sistema operativo. Posibilidad de instalar cualquier extension, configurar el sistema de archivos (e.g. XFS, ext4), ajustar parametros de kernel y herramientas de logging del OS. | **Nulo:** No hay acceso SSH ni privilegios de root al sistema operativo subyacente. Todo se administra via AWS Console, API o Parameter Groups. |
| **Alta Disponibilidad (HA)** | **Compleja/Manual:** Requiere configurar y mantener herramientas de coordinacion (e.g. Patroni, Keepalived, Consul) y replicacion fisica por streaming de forma manual. | **Out-of-the-box:** Multi-AZ configurable con un clic. AWS aprovisiona de forma automatica una replica en otra zona de disponibilidad y maneja el failover a nivel DNS en menos de 60 segundos. |
| **Respaldos y PITR** | **Manual/Custom:** Requiere herramientas como pgBackRest o Barman. El DBA debe gestionar el ciclo de vida de los WAL, la retencion en S3 y monitorear que no se llene el disco local. | **Automatizado:** Snapshots diarios automaticos y copias continuas de WAL hacia S3 gestionadas por AWS. Permite realizar Point-in-Time Recovery a cualquier segundo de la ventana de retencion. |
| **Parches y Actualizaciones** | **Manual:** El DBA debe programar ventanas de mantenimiento, actualizar paquetes (`dnf update`), gestionar compatibilidades de librerias de extensiones y reiniciar el servicio. | **Programado:** AWS realiza actualizaciones menores de forma automatica dentro de ventanas de mantenimiento predefinidas. Las actualizaciones mayores se pueden lanzar con un solo comando. |
| **Escalabilidad** | **Manual:** Requiere modificar el tamano del host, ampliar el disco EBS manualmente y extender el sistema de archivos (como `xfs_growfs`), lo que puede implicar downtime. | **Automatizada:** Permite el auto-scaling de almacenamiento (hasta 64 TB) sin interrupcion. El cambio de tipo de instancia (CPU/RAM) requiere un breve reinicio de menos de 30 segundos. |
| **Soporte de Extensiones** | **Ilimitado:** Se puede compilar desde fuentes o instalar cualquier extension (e.g. compilar pgAudit como se hizo en la Seccion 6). | **Limitado:** Solo permite utilizar las extensiones que se encuentran en la lista oficial aprobada por AWS. No se pueden instalar extensiones personalizadas. |

---

## 2. Consideraciones Clave para la Toma de Decisiones

### 2.1 Control
- **Elegir Self-Managed si:**
  - Su aplicacion requiere extensiones propietarias o personalizadas que no estan soportadas por AWS RDS.
  - Necesita integrar agentes a nivel de sistema operativo para monitoreo corporativo especifico, antivirus o auditorias de kernel.
  - Desea optimizar PostgreSQL al limite modificando parametros especificos de sysctl en Linux.
- **Elegir RDS si:**
  - El equipo prefiere delegar las tareas repetitivas de administracion (respaldos, failover, parches) y enfocarse en la optimizacion de queries y diseno logico de base de datos.

### 2.2 Disponibilidad
- **EC2 (Self-Managed):** Alcanzar un SLA de 99.99% requiere una arquitectura compleja y costosa de mantener (multiples servidores en diferentes AZs, balanceadores, software de failover y supervision activa 24/7 por ingenieros especializados).
- **AWS RDS:** Con la opcion **Multi-AZ**, AWS ofrece un SLA de disponibilidad del 99.95% de forma nativa. AWS replica los datos de forma sincrona en una instancia secundaria oculta y redirige el endpoint DNS de forma transparente ante fallos de hardware o caida del nodo principal.

### 2.3 Costo (TCO - Total Cost of Ownership)
- **Costo de Computo Directo:** AWS RDS tiene un costo de licenciamiento/infraestructura aproximadamente un 30% a 50% mayor comparado con una instancia EC2 del mismo tamano (debido al cargo por el software de gestion y administracion de AWS).
- **Costo Operativo Oculto:** Aunque EC2 es mas economico a nivel de infraestructura pura, requiere mas horas de ingenieria para mantenimiento de backups, parches de seguridad, resolucion de incidentes y diseno de HA. Para empresas con equipos pequeños de operacion, RDS reduce significativamente el Costo Total de Propiedad (TCO) al liberar recursos humanos.

---

## 3. Escenarios Recomendados de Seleccion

### Escenario A: Elegir AWS RDS (Recomendado para la mayoria de aplicaciones OLTP)
- Aplicaciones SaaS en crecimiento, tiendas e-commerce de produccion y APIs corporativas.
- Cargas de trabajo transaccionales donde la perdida de datos debe ser cero (RPO = 0) y el tiempo de recuperacion minimo (RTO < 1 min) ante fallas de infraestructura.
- Equipos donde no se cuenta con un DBA dedicado de tiempo completo para tareas operativas de bajo nivel.

### Escenario B: Elegir EC2 Self-Managed (o Servidores Fisicos On-Premise)
- Bases de datos de gran escala con requisitos de compliance muy estrictos que exigen auditoria fisica del hardware o logs del kernel del OS.
- Proyectos que dependen de extensiones especializadas no soportadas (como ciertas versiones beta de extensiones GIS o analiticas).
- Escenarios de migracion "lift-and-shift" donde el software de base de datos de origen esta acoplado a scripts de shell locales que interactuan directamente con el sistema operativo de la base de datos.
