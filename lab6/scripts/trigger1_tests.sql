-- Тест 1: добавление цены без пересечения | успех

BEGIN;

INSERT INTO offer_price (offer_id, price_value, currency, starts_at, ends_at)
SELECT
    offer_id,
    price_value,
    currency,
    starts_at - INTERVAL '2 days',
    starts_at - INTERVAL '1 day'
FROM offer_price
ORDER BY starts_at, price_id
LIMIT 1;

ROLLBACK;

-- Тест 2: добавление цены с пересечением | ошибка

BEGIN;

INSERT INTO offer_price (offer_id, price_value, currency, starts_at, ends_at)
SELECT
    offer_id,
    price_value,
    currency,
    starts_at + INTERVAL '1 day',
    ends_at + INTERVAL '1 day'
FROM offer_price
ORDER BY starts_at, price_id
LIMIT 1;

ROLLBACK;

-- Тест 3: изменение цены с сохранением корректного периода | успех

BEGIN;

UPDATE offer_price
SET starts_at = starts_at + INTERVAL '1 hour'
WHERE price_id = (
    SELECT MIN(price_id)
    FROM offer_price
);

ROLLBACK;

-- Тест 4: изменение цены с появлением пересечения | ошибка

BEGIN;

UPDATE offer_price
SET ends_at = ends_at + INTERVAL '1 day'
WHERE price_id = (
    SELECT MIN(price_id)
    FROM offer_price
    WHERE ends_at IS NOT NULL
);

ROLLBACK;

-- Тест 5: добавление цены с общей границей периодов | успех

BEGIN;

INSERT INTO offer_price (offer_id, price_value, currency, starts_at, ends_at)
SELECT
    offer_id,
    price_value,
    currency,
    starts_at - INTERVAL '1 day',
    starts_at
FROM offer_price
ORDER BY starts_at, price_id
LIMIT 1;

ROLLBACK;

-- Тест 6: добавление бессрочной цены с пересечением | ошибка

BEGIN;

INSERT INTO offer_price (offer_id, price_value, currency, starts_at, ends_at)
SELECT
    offer_id,
    price_value,
    currency,
    starts_at + INTERVAL '1 day',
    NULL
FROM offer_price
ORDER BY starts_at, price_id
LIMIT 1;

ROLLBACK;