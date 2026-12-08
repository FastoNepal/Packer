# Rack Audit — Backend API

As of 2026-12-08

## Overview

Rack Audit is a free-form count, rack by rack, in the Packer app's profile menu. Staff first pick a store, then one of its audits from `GET /audit-view/`; every submit carries that `audit_id`. It submits to the same endpoint as Stock Verification, `POST /stores/stock-verifications/`.

App flow:

1. Staff open Rack Audit. The app lists stores (`GET /stores/`); staff pick one. The app lists that store's audits (`GET /audit-view/?store_id=<id>`); staff pick one, and the scanner opens for it.
2. Staff scan a rack QR. The app loads that rack's products (`POST rack/products/`).
3. Staff scan any product unit. The tag prefix (`<product_id>-…`) sets the product.
4. Staff scan as many units of that product as they find. There is no expected count.
5. Staff submit. The app sends that product's units for that rack, then returns to step 3.
6. After at least one submit on the rack, Change Rack appears and returns to step 2.
7. On leaving, staff choose Keep (resume this rack next time) or Reset (start with a new rack scan).

## Submit

`POST /stores/stock-verifications/`, packer token.

```json
{
  "audit_id": 12,
  "product": 1793,
  "product_units": ["1793-548-9889-30-11"],
  "rack_id": "fasto_rack_WAR-S-F-5-L_6714"
}
```

| Field | Type | Rule |
| --- | --- | --- |
| `audit_id` | int | The audit picked from `audit-view/` |
| `product` | int | Product of every unit sent |
| `product_units` | string[] | 1 or more unique tags; any count |
| `rack_id` | string | The rack QR value |

Stock Verification also sends `carton_id` for the main store; Rack Audit does not.

| Status | App shows |
| --- | --- |
| 200 / 201 | "Submitted", ready for the next product |
| 4xx | "Failed to submit: <message>"; a DRF field error shows as `field: message` |

## Other endpoints

`GET /audit-view/?store_id=<id>`. The app accepts a list (bare, or under `results` / `data`) of objects with `id` (or `audit_id`) and an optional `name` / `title`, or a single `{"audit_id": ...}`.

`POST /rack/products/` with `{"unique_identifier": "<rack QR>"}` validates the rack and names its products. The app reads `products[].id`, `name`, `quantity` (also used by Lost Item).
