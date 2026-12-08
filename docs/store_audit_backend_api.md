# Store Audit — Backend API Spec

As of 2026-12-08

## Overview

Store Audit needs one changed endpoint, `POST /staff/packer/stock-audit/item/`: it must accept `audit_type: "store"`, an optional `rack_identifier`, and any number of scanned units. No new endpoints are needed.

Store Audit is a free-form count, rack by rack. It sits beside the existing list-based Stock Audit as a separate menu item in the Packer app and uses the same audit session.

App flow:

1. Staff open Store Audit. If no audit session exists, the app starts one (`POST stock-audit/start/`). If the session is completed, the menu is blocked.
2. Staff scan a rack QR. The app loads that rack's products (`POST rack/products/`).
3. Staff scan any product unit. The tag prefix (`<product_id>-…`) sets the product.
4. Staff scan as many units of that product as they physically find. There is no expected count: fewer or more than stock is valid.
5. Staff submit. The app sends one audit item for that product on that rack, then returns to step 3.
6. Staff can change rack at any time when no product is in progress, which returns to step 2.

The app build is live on `dev` (commit `39a29ea`); it fails on submit until the backend changes below ship.

## Submit audit item

`POST /staff/packer/stock-audit/item/` records the units counted for one product on one rack. Auth: packer token, as today. The list-based Stock Audit keeps calling it unchanged, without `rack_identifier`.

```json
{
  "audit_id": 1,
  "product_id": 42,
  "audit_type": "store",
  "scanned_tags": ["42-a1b2", "42-c3d4"],
  "rack_identifier": "rack-xyz"
}
```

| Field | Type | Required | Change | Rule |
| --- | --- | --- | --- | --- |
| `audit_id` | int | yes | none | Must be the packer's current audit, not completed |
| `product_id` | int | yes | none | Any product in the store, not only the audit's expected list |
| `audit_type` | string | yes | new value `store` | Existing values `random`, `most_sold`, `most_lost` keep working |
| `scanned_tags` | string[] | yes | count rule relaxed | 1 or more unique tags; any count, no match to expected stock |
| `rack_identifier` | string | no | new field | The rack QR value; store it on the audit item when present |

Validation for `audit_type: "store"`:

- Reject a tag that does not exist, or that belongs to a product other than `product_id`.
- Reject a `rack_identifier` that does not match a rack in the packer's store.
- Do not reject because the count differs from system stock, or the product is not on that rack.

| Status | When | App shows |
| --- | --- | --- |
| 200 | Saved | "Submitted", ready for the next product |
| 400 | Validation failed; body names the bad field or tags | "Failed to submit: <message>" |
| 404 | `audit_id` not found | same |
| 409 | Audit already completed | same |

The app reads only the status code on success, so the 200 body can stay as it is today.

## Storage rules

A store-audit item is keyed by audit, product and rack, so the same product counted on two racks keeps both counts.

| Key | Second submit with the same key | Different rack, same product |
| --- | --- | --- |
| (`audit_id`, `product_id`, `rack_identifier`) | Replaces that rack's tags (staff recounted it) | New row; both counts kept |

- Product total for the audit = the sum of unique tags across its racks. A tag submitted under two racks counts once; keep the latest rack for it.
- Store `audit_type`, `rack_identifier`, the scanned tags, the packer and the submit time on each item.
- Items with no `rack_identifier` (the list-based Stock Audit) keep today's behaviour: one item per (`audit_id`, `product_id`).
- Whether store-audit items count toward `completed_products` is undecided; see open questions.

## Existing endpoints the app relies on

These three endpoints need no change; the app depends on the response fields listed.

| Endpoint | Used for | Fields the app reads |
| --- | --- | --- |
| `POST /staff/packer/stock-audit/start/` | Start the session when the packer summary says `not_created` | status code only |
| `GET /staff/packer/stock-audit/` | Get the current `audit_id` when the scanner opens | `audit_id` (must be set once the audit has started) |
| `POST /rack/products/` with `{"unique_identifier": "<rack QR>"}` | Validate the rack and show product names | `products[].id`, `name`, `quantity` (already used by Lost Item) |

The packer summary's `audit_status` (`not_created`, `ongoing`, `completed`) decides whether the menu starts, opens, or blocks Store Audit.

## Open questions and acceptance

Open questions:

- Do store-audit items count toward `completed_products` / `expected_products` in the stock-audit list response, or are they reported separately?
- Should a store-audit item for a product not on the scanned rack be flagged in reports (the app already warns staff but allows it)?
- Who sees the store-audit results (variance per product and per rack), and through which report or admin screen?

Acceptance checklist:

- [ ] `audit_type: "store"` accepted for any product in the store
- [ ] Optional `rack_identifier` accepted, validated and stored
- [ ] Any count of tags accepted; unknown tags and tags of another product rejected with 400
- [ ] Same product on two racks keeps both counts; same rack resubmitted replaces its count
- [ ] Submit on a completed audit returns 409
- [ ] List-based Stock Audit submits (no `rack_identifier`) behave exactly as before
- [ ] `GET stock-audit/` returns `audit_id` for an ongoing audit
