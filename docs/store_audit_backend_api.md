# Rack Audit — Backend API

As of 2026-12-08

## Overview

Rack Audit is a free-form count, rack by rack, in the Packer app's profile menu. Staff first pick a store; its audit comes from `POST /audit-view/`; every submit carries that `audit_id`. It submits to the same endpoint as Stock Verification, `POST /stores/stock-verifications/`.

App flow:

1. Staff open Rack Audit and see store cards (`GET /stores/`). Start Audit on a card gets that store's `audit_id` (`POST /audit-view/?store_id=<id>`) and opens the rack scanner.
2. Staff scan a rack QR. The app loads that rack's products (`POST rack/products/`).
3. Staff scan any product unit. The tag prefix (`<product_id>-…`) sets the product.
4. Staff scan as many units of that product as they find. There is no expected count.
5. Staff submit. The app sends that product's units for that rack, then returns to step 3.
6. After at least one submit on the rack, Change Rack appears and returns to step 2. After Change Rack, scanning the new rack asks "Move <last submitted product> to rack <name>?" (no product scan) and on OK calls `POST /update-product-availabilty-rack/` with `{"rack_identifier": "<rack QR>", "product_id": <id>}`.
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
| `audit_id` | int | From `audit-view/` for the chosen store |
| `product` | int | Product of every unit sent |
| `product_units` | string[] | 1 or more unique tags; any count |
| `rack_id` | string | The rack QR value |

Stock Verification also sends `carton_id` for the main store; Rack Audit does not.

| Status | App shows |
| --- | --- |
| 200 / 201 | "Submitted", ready for the next product |
| 4xx | "Failed to submit: <message>"; a DRF field error shows as `field: message` |

## Other endpoints

`POST /audit-view/?store_id=<id>`, with `{"store_id": <id>}` in the body too (GET returns 405). The app reads `audit_id`; without it, it shows "No audit found for this store."

`POST /rack/products/` with `{"unique_identifier": "<rack QR>"}` validates the rack and names its products. The app reads `products[].id`, `name`, `quantity` (also used by Lost Item).
