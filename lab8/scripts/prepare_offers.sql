UPDATE seller_offer
SET available_quantity = 1
WHERE offer_id IN (5, 7)
RETURNING offer_id, available_quantity;