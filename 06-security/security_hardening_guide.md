# Guía de Reforzamiento de Seguridad - PostgreSQL 16

Esta guía documenta las configuraciones de seguridad, permisos DDL, políticas de Row-Level Security (RLS) y enmascaramiento dinámico de datos implementados en el servidor PostgreSQL 16 autogestionado (EC2 AWS).

---

## 1. Cifrado de Conexiones SSL/TLS

Las conexiones a la base de datos se cifran mediante TLS v1.3 con un cifrado GCM de 256 bits, protegiendo las credenciales y el contenido de las consultas frente a la interceptación en la red.

### 1.1 Generación de Certificados SSL

Se generaron una Autoridad Certificadora (CA) personalizada y certificados de servidor localmente en el host EC2 mediante el siguiente script de automatización:

* **Ruta del script:** `/var/lib/pgsql/scripts/generate_certs.sh`
* **Ejecución:** `sudo bash /var/lib/pgsql/scripts/generate_certs.sh`

```bash
#!/bin/bash
set -e

# Target SSL certificates directory
SSL_DIR="/var/lib/pgsql/data/ssl_certs"
mkdir -p "$SSL_DIR"
cd "$SSL_DIR"

# 1. Generate CA key and certificate
openssl req -new -x509 -days 3650 -nodes -newkey rsa:2048 \
  -keyout ca.key -out ca.crt \
  -subj "/CN=LiteThinking-Database-CA"

# 2. Generate Server key and CSR
openssl req -new -nodes -newkey rsa:2048 \
  -keyout server.key -out server.csr \
  -subj "/CN=32.194.43.50"

# 3. Sign the Server Certificate with the CA
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 3650

# 4. Cleanup and correct permissions
rm -f server.csr ca.srl
chmod 600 server.key ca.key
chmod 644 server.crt ca.crt
chown -R postgres:postgres "$SSL_DIR"
```

> **Nota para entornos de producción:** El enfoque de CA autofirmada utilizado en este script es adecuado para entornos de desarrollo y pruebas. En producción, los certificados deben ser emitidos por una CA interna o externa de confianza (por ejemplo, AWS Certificate Manager Private CA, HashiCorp Vault PKI, o Let's Encrypt para endpoints públicos) a fin de permitir la validación completa de la cadena de certificados por parte de los clientes y cumplir con los requisitos de seguridad empresarial.

### 1.2 Configuración del Motor (`postgresql.conf`)

```ini
ssl = on
ssl_ca_file = 'ssl_certs/ca.crt'
ssl_cert_file = 'ssl_certs/server.crt'
ssl_key_file = 'ssl_certs/server.key'
```

### 1.3 Forzar SSL en las Reglas de Autenticación (`pg_hba.conf`)

```
# IPv4 Local loopback (allows local CLI/monitoring connections)
host    all             all             127.0.0.1/32            scram-sha-256
host    all             all             ::1/128                 scram-sha-256

# Remote connections (Forces SSL + scram-sha-256)
hostssl    all             all             0.0.0.0/0               scram-sha-256
```

### 1.4 Verificación de la Sesión TLS Activa

```sql
SELECT pid, ssl, version, cipher, bits 
FROM pg_stat_ssl 
WHERE pid = pg_backend_pid();
```

Salida esperada que confirma el cifrado TLS v1.3:

```
  pid   | ssl | version |         cipher         | bits
--------+-----+---------+------------------------+------
 173457 | t   | TLSv1.3 | TLS_AES_256_GCM_SHA384 |  256
(1 row)
```

#### Evidencia:
![Active TLS session verification output](./screenshots/01-ssl-active-session.png)

---

## 2. Separación de Roles y Privilegio Mínimo

Se crearon roles para restringir el acceso en función de las responsabilidades de cada perfil, utilizando el script de definición SQL [create_roles_rls_masking.sql](./scripts/create_roles_rls_masking.sql):

### 2.1 Jerarquía de Roles

| Rol | Destinatario | Privilegios Otorgados |
|-----|--------------|----------------------|
| `db_readonly` | Analistas de datos | `CONNECT` a la base de datos, `USAGE` sobre el esquema, `SELECT` sobre todas las tablas. |
| `db_readwrite` | Backend de la aplicación | `CONNECT` a la base de datos, `USAGE` sobre el esquema, `SELECT`, `INSERT`, `UPDATE`, `DELETE` sobre todas las tablas. |
| `db_admin` | DBAs | Permisos DDL/DML completos o superusuario. Omite las políticas RLS por ser propietario de las tablas. |

### 2.2 Procedimiento de Baja (Revocación de Acceso)

```sql
-- 1. Terminate all active sessions for the user
SELECT pg_terminate_backend(pid) 
FROM pg_stat_activity 
WHERE usename = 'employee_user';

-- 2. Revoke database and schema privileges
REVOKE ALL PRIVILEGES ON DATABASE ecommerce FROM employee_user;
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM employee_user;

-- 3. Drop default privileges if defined
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM employee_user;

-- 4. Reassign object ownership (if they own any tables) - must run BEFORE DROP OWNED BY
-- REASSIGN OWNED BY employee_user TO db_admin;

-- 5. Drop the user account
DROP USER IF EXISTS employee_user;
```

---

## 3. Row-Level Security (RLS)

### 3.1 Configuración de la Política

```sql
ALTER TABLE customers ENABLE ROW LEVEL SECURITY;

CREATE POLICY customers_regional_policy ON customers
    FOR SELECT
    TO db_readonly
    USING (customer_state = 'SP');
```

### 3.2 Verificación de la Política
* **Consulta de administrador (`db_admin`):**
  ```sql
  SELECT DISTINCT customer_state FROM customers LIMIT 3;
  -- Result: AC, AL, AM (RLS bypassed for table owners)
  ```
* **Consulta de analista (`analyst_user`):**
  ```sql
  SELECT DISTINCT customer_state FROM customers LIMIT 3;
  -- Result: SP (RLS filters output to assigned region only)
  ```

#### Evidencia:
![Row-Level Security regional policy verification](./screenshots/02-rls-regional-policy-verification.png)

---

## 4. Enmascaramiento Dinámico de Datos

### 4.1 Configuración de la Vista de Enmascaramiento

```sql
CREATE OR REPLACE VIEW v_payments AS
SELECT 
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value,
    CASE 
        -- If the user has the db_admin role, show the unmasked card number
        WHEN pg_has_role(current_user, 'db_admin', 'member') THEN card_number
        -- Otherwise, mask the credit card numbers (revealing only the last 4 digits)
        ELSE 'XXXX-XXXX-XXXX-' || RIGHT(card_number, 4)
    END AS card_number
FROM payments;
```

### 4.2 Verificación del Enmascaramiento
* **Consulta de administrador (`db_admin`):**
  ```sql
  SELECT card_number FROM v_payments WHERE card_number IS NOT NULL LIMIT 2;
  -- Result: 4111-2222-3333-0108 (full number visible)
  ```
* **Consulta de analista (`analyst_user`):**
  ```sql
  SELECT card_number FROM v_payments WHERE card_number IS NOT NULL LIMIT 2;
  -- Result: XXXX-XXXX-XXXX-0108 (masked, last 4 digits only)
  ```

#### Evidencia:
![Dynamic Data Masking verification](./screenshots/03-data-masking-verification.png)
