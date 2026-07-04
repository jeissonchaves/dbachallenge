#!/bin/bash
# Standalone shell script to generate PostgreSQL SSL Self-Signed Certificates
# Run this script as root/sudo on the PostgreSQL host.

set -e

# Target SSL certificates directory
SSL_DIR="/var/lib/pgsql/data/ssl_certs"
echo "Creating SSL directory: $SSL_DIR"
mkdir -p "$SSL_DIR"
cd "$SSL_DIR"

echo "1. Generating Certificate Authority (CA) key and certificate..."
openssl req -new -x509 -days 3650 -nodes -newkey rsa:2048 \
  -keyout ca.key -out ca.crt \
  -subj "/CN=LiteThinking-Database-CA"

echo "2. Generating Server key and Certificate Signing Request (CSR)..."
openssl req -new -nodes -newkey rsa:2048 \
  -keyout server.key -out server.csr \
  -subj "/CN=32.194.43.50"

echo "3. Signing the Server Certificate with the CA..."
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 3650

echo "4. Removing temporary CSR files..."
rm -f server.csr ca.srl

echo "5. Restricting file permissions (Required by PostgreSQL engine)..."
chmod 600 server.key ca.key
chmod 644 server.crt ca.crt
chown -R postgres:postgres "$SSL_DIR"

echo "SSL Certificate Generation Complete."
ls -la "$SSL_DIR"
