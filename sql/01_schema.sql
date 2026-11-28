-- BookMyShow ticketing schema (MySQL 8.0.16+; CHECK constraints are enforced from 8.0.16)
CREATE DATABASE IF NOT EXISTS bookmyshow CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE bookmyshow;

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS payment_webhook_event, payment, booking_seat, booking, screening_seat,
                     screening_price, screening, movie, seat, screen_row, screen, theatre,
                     city, app_user;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE city (
  city_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name     VARCHAR(100) NOT NULL,
  state    VARCHAR(100) NOT NULL,
  UNIQUE KEY uq_city_name_state (name, state)
) ENGINE=InnoDB;

CREATE TABLE theatre (
  theatre_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  city_id    INT UNSIGNED NOT NULL,
  name       VARCHAR(150) NOT NULL,
  address    VARCHAR(255) NOT NULL,
  UNIQUE KEY uq_theatre_city_name (city_id, name),
  CONSTRAINT fk_theatre_city FOREIGN KEY (city_id) REFERENCES city (city_id)
) ENGINE=InnoDB;

CREATE TABLE screen (
  screen_id  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  theatre_id INT UNSIGNED NOT NULL,
  name       VARCHAR(50) NOT NULL,
  UNIQUE KEY uq_screen_theatre_name (theatre_id, name),
  CONSTRAINT fk_screen_theatre FOREIGN KEY (theatre_id) REFERENCES theatre (theatre_id)
) ENGINE=InnoDB;

-- Category lives on the row, not the seat: seat -> row -> category, so no transitive dependency.
CREATE TABLE screen_row (
  screen_row_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  screen_id     INT UNSIGNED NOT NULL,
  row_label     VARCHAR(5) NOT NULL,
  category      ENUM('REGULAR', 'PREMIUM', 'RECLINER') NOT NULL,
  UNIQUE KEY uq_screen_row (screen_id, row_label),
  CONSTRAINT fk_screen_row_screen FOREIGN KEY (screen_id) REFERENCES screen (screen_id)
) ENGINE=InnoDB;

-- Physical seat layout. Immutable per screen.
CREATE TABLE seat (
  seat_id       BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  screen_row_id BIGINT UNSIGNED NOT NULL,
  seat_number   SMALLINT UNSIGNED NOT NULL,
  UNIQUE KEY uq_seat_row_number (screen_row_id, seat_number),
  CONSTRAINT fk_seat_row FOREIGN KEY (screen_row_id) REFERENCES screen_row (screen_row_id)
) ENGINE=InnoDB;

CREATE TABLE movie (
  movie_id         INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title            VARCHAR(200) NOT NULL,
  language         VARCHAR(40) NOT NULL,
  release_year     SMALLINT UNSIGNED NOT NULL,
  duration_minutes SMALLINT UNSIGNED NOT NULL,
  certificate      VARCHAR(10) NOT NULL,
  UNIQUE KEY uq_movie_title_lang_year (title, language, release_year)
) ENGINE=InnoDB;

-- A movie playing on one screen at one date/time. Theatre is reached via screen; end time is derived from movie duration, so neither is stored.
CREATE TABLE screening (
  screening_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  screen_id    INT UNSIGNED NOT NULL,
  movie_id     INT UNSIGNED NOT NULL,
  show_date    DATE NOT NULL,
  start_time   TIME NOT NULL,
  UNIQUE KEY uq_screening_slot (screen_id, show_date, start_time),
  KEY ix_screening_date_screen_time (show_date, screen_id, start_time),
  KEY ix_screening_movie (movie_id),
  CONSTRAINT fk_screening_screen FOREIGN KEY (screen_id) REFERENCES screen (screen_id),
  CONSTRAINT fk_screening_movie FOREIGN KEY (movie_id) REFERENCES movie (movie_id)
) ENGINE=InnoDB;

-- Price is per screening and category. Never stored on the seat.
CREATE TABLE screening_price (
  screening_id BIGINT UNSIGNED NOT NULL,
  category     ENUM('REGULAR', 'PREMIUM', 'RECLINER') NOT NULL,
  price        DECIMAL(8, 2) NOT NULL CHECK (price >= 0),
  PRIMARY KEY (screening_id, category),
  CONSTRAINT fk_price_screening FOREIGN KEY (screening_id) REFERENCES screening (screening_id)
) ENGINE=InnoDB;

CREATE TABLE app_user (
  user_id    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  full_name  VARCHAR(120) NOT NULL,
  email      VARCHAR(255) NOT NULL,
  phone      VARCHAR(20) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_app_user_email (email),
  UNIQUE KEY uq_app_user_phone (phone)
) ENGINE=InnoDB;

-- A booking is a PENDING hold until it is CONFIRMED by a successful payment, or EXPIRED/CANCELLED.
CREATE TABLE booking (
  booking_id   BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id      BIGINT UNSIGNED NOT NULL,
  screening_id BIGINT UNSIGNED NOT NULL,
  status       ENUM('PENDING', 'CONFIRMED', 'EXPIRED', 'CANCELLED') NOT NULL,
  expires_at   DATETIME NULL,
  created_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  KEY ix_booking_user (user_id),
  KEY ix_booking_screening (screening_id),
  KEY ix_booking_status_expiry (status, expires_at),
  CONSTRAINT ck_booking_pending_has_expiry CHECK (status <> 'PENDING' OR expires_at IS NOT NULL),
  CONSTRAINT fk_booking_user FOREIGN KEY (user_id) REFERENCES app_user (user_id),
  CONSTRAINT fk_booking_screening FOREIGN KEY (screening_id) REFERENCES screening (screening_id)
) ENGINE=InnoDB;

-- Lock row for one seat in one screening. status is the lock state; version is the optimistic-concurrency token.
-- The holder is not stored here; it lives in booking_seat. Keeping it out avoids the transitive FD booking_id -> screening_id.
CREATE TABLE screening_seat (
  screening_seat_id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  screening_id      BIGINT UNSIGNED NOT NULL,
  seat_id           BIGINT UNSIGNED NOT NULL,
  status            ENUM('AVAILABLE', 'HELD', 'BOOKED') NOT NULL DEFAULT 'AVAILABLE',
  version           INT UNSIGNED NOT NULL DEFAULT 0,
  UNIQUE KEY uq_screening_seat (screening_id, seat_id),
  KEY ix_screening_seat_status (screening_id, status),
  CONSTRAINT fk_screening_seat_screening FOREIGN KEY (screening_id) REFERENCES screening (screening_id),
  CONSTRAINT fk_screening_seat_seat FOREIGN KEY (seat_id) REFERENCES seat (seat_id)
) ENGINE=InnoDB;

-- Active claim: one row per seat currently HELD or BOOKED. UNIQUE(screening_seat_id) makes a double claim a constraint violation.
-- Claim rows and their price snapshot are deleted when a hold expires or is cancelled; the booking row itself is kept.
CREATE TABLE booking_seat (
  booking_id        BIGINT UNSIGNED NOT NULL,
  screening_seat_id BIGINT UNSIGNED NOT NULL,
  price_paid        DECIMAL(8, 2) NOT NULL CHECK (price_paid >= 0),
  PRIMARY KEY (booking_id, screening_seat_id),
  UNIQUE KEY uq_booking_seat_claim (screening_seat_id),
  CONSTRAINT fk_booking_seat_booking FOREIGN KEY (booking_id) REFERENCES booking (booking_id),
  CONSTRAINT fk_booking_seat_screening_seat FOREIGN KEY (screening_seat_id) REFERENCES screening_seat (screening_seat_id)
) ENGINE=InnoDB;

CREATE TABLE payment (
  payment_id      BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_id      BIGINT UNSIGNED NOT NULL,
  provider        VARCHAR(30) NOT NULL,
  provider_txn_id VARCHAR(100) NOT NULL,
  amount          DECIMAL(10, 2) NOT NULL CHECK (amount >= 0),
  status          ENUM('INITIATED', 'SUCCEEDED', 'FAILED') NOT NULL,
  created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_payment_provider_txn (provider, provider_txn_id),
  KEY ix_payment_booking (booking_id),
  CONSTRAINT fk_payment_booking FOREIGN KEY (booking_id) REFERENCES booking (booking_id)
) ENGINE=InnoDB;

-- Idempotency log. The unique key on (provider, provider_event_id) is what makes redelivered webhooks no-ops.
CREATE TABLE payment_webhook_event (
  event_id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  provider          VARCHAR(30) NOT NULL,
  provider_event_id VARCHAR(100) NOT NULL,
  event_type        VARCHAR(50) NOT NULL,
  provider_txn_id   VARCHAR(100) NOT NULL,
  payload           JSON NOT NULL,
  received_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  processed_at      TIMESTAMP NULL,
  UNIQUE KEY uq_webhook_provider_event (provider, provider_event_id)
) ENGINE=InnoDB;
