# Diagrama Entidad-Relación (ERD) — Modelo de Datos E-Commerce

Este documento contiene el Diagrama Entidad-Relación (ERD) que describe el diseño físico de la base de datos `ecommerce` utilizada en todas las pruebas. El diseño se encuentra normalizado en tercera forma de normalización (3NF) para optimizar el rendimiento y la integridad de las transacciones OLTP.

---

## 1. Diagrama Visual (Mermaid)

El siguiente gráfico de flujo representa la topología de tablas, columnas principales, llaves primarias (PK), llaves foráneas (FK) y sus respectivas relaciones de cardinalidad:

```mermaid
erDiagram
    CUSTOMERS {
        varchar customer_id PK
        int customer_zip_code_prefix
        varchar customer_city
        char customer_state
    }
    
    PRODUCTS {
        varchar product_id PK
        varchar product_category_name
        int product_name_lenght
        int product_description_lenght
        int product_photos_qty
        int product_weight_g
        int product_length_cm
        int product_height_cm
        int product_width_cm
    }
    
    ORDERS {
        varchar order_id PK
        varchar customer_id FK
        varchar order_status
        timestamp order_purchase_timestamp
        timestamp order_approved_at
        timestamp order_delivered_carrier_date
        timestamp order_delivered_customer_date
        timestamp order_estimated_delivery_date
    }
    
    ORDER_ITEMS {
        varchar order_id PK "FK"
        int order_item_id PK
        varchar product_id FK
        varchar seller_id
        timestamp shipping_limit_date
        numeric price
        numeric freight_value
    }
    
    PAYMENTS {
        varchar order_id PK "FK"
        int payment_sequential PK
        varchar payment_type
        int payment_installments
        numeric payment_value
        varchar card_number
    }

    CUSTOMERS ||--o{ ORDERS : "realiza"
    ORDERS ||--|{ ORDER_ITEMS : "contiene"
    ORDERS ||--|{ PAYMENTS : "se paga con"
    PRODUCTS ||--o{ ORDER_ITEMS : "se incluye en"
```
