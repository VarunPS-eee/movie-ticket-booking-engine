USE bookmyshow;

INSERT INTO city (name, state) VALUES
  ('Bengaluru', 'Karnataka'),
  ('Mumbai', 'Maharashtra');

INSERT INTO theatre (city_id, name, address) VALUES
  (1, 'PVR Forum Mall', 'Koramangala, Bengaluru'),
  (2, 'INOX Phoenix', 'Lower Parel, Mumbai');

INSERT INTO screen (theatre_id, name) VALUES
  (1, 'Audi 1'),
  (1, 'Audi 2'),
  (2, 'Screen 1');

INSERT INTO screen_row (screen_id, row_label, category) VALUES
  (1, 'A', 'REGULAR'), (1, 'B', 'REGULAR'), (1, 'C', 'PREMIUM'), (1, 'D', 'RECLINER'),
  (2, 'A', 'REGULAR'), (2, 'B', 'PREMIUM'),
  (3, 'A', 'REGULAR'), (3, 'B', 'RECLINER');

INSERT INTO seat (screen_row_id, seat_number)
SELECT r.screen_row_id, n.num
FROM screen_row r
CROSS JOIN (SELECT 1 AS num UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
            UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8) n;

INSERT INTO movie (title, language, release_year, duration_minutes, certificate) VALUES
  ('The Midnight Relay', 'Kannada', 2026, 150, 'UA'),
  ('Silver Monsoon', 'English', 2026, 165, 'UA'),
  ('Quantum Bazaar', 'Telugu', 2026, 170, 'UA'),
  ('Lantern Road', 'Hindi', 2026, 140, 'A');

INSERT INTO app_user (full_name, email, phone) VALUES
  ('Asha Rao', 'asha.rao@example.com', '+919800000001'),
  ('Ravi Kumar', 'ravi.kumar@example.com', '+919800000002'),
  ('Meera Iyer', 'meera.iyer@example.com', '+919800000003');

-- screening_id 1-3: Audi 1, 4-6: Audi 2, 7: INOX Screen 1
INSERT INTO screening (screen_id, movie_id, show_date, start_time) VALUES
  (1, 1, '2026-12-01', '10:30:00'),
  (1, 2, '2026-12-01', '14:00:00'),
  (1, 1, '2026-12-01', '18:30:00'),
  (2, 3, '2026-12-01', '11:00:00'),
  (2, 4, '2026-12-01', '19:15:00'),
  (2, 2, '2026-12-02', '13:00:00'),
  (3, 4, '2026-12-01', '16:00:00');

INSERT INTO screening_price (screening_id, category, price)
SELECT sc.screening_id, p.category, p.price
FROM screening sc
CROSS JOIN (SELECT 'REGULAR' AS category, 200.00 AS price
            UNION ALL SELECT 'PREMIUM', 350.00
            UNION ALL SELECT 'RECLINER', 500.00) p;

INSERT INTO screening_seat (screening_id, seat_id)
SELECT sc.screening_id, st.seat_id
FROM screening sc
JOIN screen_row r ON r.screen_id = sc.screen_id
JOIN seat st ON st.screen_row_id = r.screen_row_id;

-- Booking 1: CONFIRMED. Asha holds Audi 1 row A seats 1-2 for the 10:30 show.
INSERT INTO booking (booking_id, user_id, screening_id, status, expires_at) VALUES
  (1, 1, 1, 'CONFIRMED', NULL);

-- Booking 2: PENDING hold. Ravi is mid-checkout on Audi 1 row C seats 1-2, hold expires 2026-11-30 20:00.
INSERT INTO booking (booking_id, user_id, screening_id, status, expires_at) VALUES
  (2, 2, 1, 'PENDING', '2026-11-30 20:00:00');

-- Booking 3: EXPIRED. Meera's hold timed out; its seats were released and no claim rows remain.
INSERT INTO booking (booking_id, user_id, screening_id, status, expires_at) VALUES
  (3, 3, 1, 'EXPIRED', '2026-11-20 10:00:00');

UPDATE screening_seat ss
JOIN seat st ON st.seat_id = ss.seat_id
JOIN screen_row r ON r.screen_row_id = st.screen_row_id
SET ss.status = 'BOOKED', ss.version = ss.version + 1
WHERE ss.screening_id = 1 AND r.screen_id = 1 AND r.row_label = 'A' AND st.seat_number IN (1, 2);

INSERT INTO booking_seat (booking_id, screening_seat_id, price_paid)
SELECT 1, ss.screening_seat_id, sp.price
FROM screening_seat ss
JOIN seat st ON st.seat_id = ss.seat_id
JOIN screen_row r ON r.screen_row_id = st.screen_row_id
JOIN screening_price sp ON sp.screening_id = ss.screening_id AND sp.category = r.category
WHERE ss.screening_id = 1 AND r.screen_id = 1 AND r.row_label = 'A' AND st.seat_number IN (1, 2);

UPDATE screening_seat ss
JOIN seat st ON st.seat_id = ss.seat_id
JOIN screen_row r ON r.screen_row_id = st.screen_row_id
SET ss.status = 'HELD', ss.version = ss.version + 1
WHERE ss.screening_id = 1 AND r.screen_id = 1 AND r.row_label = 'C' AND st.seat_number IN (1, 2);

INSERT INTO booking_seat (booking_id, screening_seat_id, price_paid)
SELECT 2, ss.screening_seat_id, sp.price
FROM screening_seat ss
JOIN seat st ON st.seat_id = ss.seat_id
JOIN screen_row r ON r.screen_row_id = st.screen_row_id
JOIN screening_price sp ON sp.screening_id = ss.screening_id AND sp.category = r.category
WHERE ss.screening_id = 1 AND r.screen_id = 1 AND r.row_label = 'C' AND st.seat_number IN (1, 2);

INSERT INTO payment (booking_id, provider, provider_txn_id, amount, status) VALUES
  (1, 'mockpay', 'mp_txn_0001', 400.00, 'SUCCEEDED'),
  (2, 'mockpay', 'mp_txn_0002', 700.00, 'INITIATED');

INSERT INTO payment_webhook_event (provider, provider_event_id, event_type, provider_txn_id, payload, processed_at) VALUES
  ('mockpay', 'evt_0001', 'payment.succeeded', 'mp_txn_0001', '{"amount": 400.00, "currency": "INR"}', CURRENT_TIMESTAMP);
