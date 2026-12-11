-- W29C: candidate schema; apply ONLY to a disposable local CI database.
-- Not installed on Neon, not wired to API-Football, not a production migration.
-- A trusted reconciler is still required. Never set coverage_verified from a
-- browser, configuration assertion, or partial view of provider consumers.
BEGIN;
CREATE SCHEMA web_quota_candidate;
REVOKE ALL ON SCHEMA web_quota_candidate FROM PUBLIC;
CREATE TABLE web_quota_candidate.control (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  coverage_verified boolean NOT NULL DEFAULT false,
  observed_at timestamptz,
  daily_limit integer CHECK (daily_limit > 0),
  daily_remaining integer CHECK (daily_remaining BETWEEN 0 AND daily_limit),
  minute_limit integer CHECK (minute_limit > 0),
  minute_remaining integer CHECK (minute_remaining BETWEEN 0 AND minute_limit),
  -- Only advance if all earlier attempts are proven reflected by the provider.
  observed_through bigint NOT NULL DEFAULT 0 CHECK (observed_through >= 0)
);
INSERT INTO web_quota_candidate.control DEFAULT VALUES;
CREATE TABLE web_quota_candidate.attempt (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  client text NOT NULL CHECK (client IN ('ios','web')),
  reserved_at timestamptz NOT NULL,
  completed_at timestamptz,
  outcome boolean,
  CHECK ((completed_at IS NULL) = (outcome IS NULL))
);
CREATE INDEX ON web_quota_candidate.attempt (reserved_at,client);
REVOKE ALL ON ALL TABLES IN SCHEMA web_quota_candidate FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA web_quota_candidate FROM PUBLIC;

-- One reservation consumes one attempt permanently, even on timeout or crash.
-- No refund, automatic rollover approval, cache implementation or transport.
-- The same control row must serialize ALL future consumer/reconciler operations.
CREATE FUNCTION web_quota_candidate.reserve(p_client text) RETURNS bigint
LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path = pg_catalog, web_quota_candidate
AS $$
DECLARE
  c web_quota_candidate.control%ROWTYPE;
  n timestamptz;
  start_utc timestamptz;
  total_n bigint;
  client_n bigint;
  minute_n bigint;
  web_minute_n bigint;
  unobserved_n bigint;
  last_id bigint;
  granted bigint;
BEGIN
  IF p_client IS NULL OR p_client NOT IN ('ios','web') THEN RETURN NULL; END IF;
  SELECT * INTO c FROM web_quota_candidate.control WHERE singleton FOR UPDATE;
  n := clock_timestamp();
  start_utc := date_trunc('day', n AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
  IF NOT FOUND OR c.coverage_verified IS DISTINCT FROM true OR
     c.observed_at IS NULL OR c.observed_at < start_utc OR c.observed_at > n OR
     n-c.observed_at > interval '15 seconds' OR
     c.daily_limit IS DISTINCT FROM 7500 OR c.daily_remaining IS NULL OR
     c.minute_limit IS NULL OR c.minute_remaining IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT coalesce(max(id),0) INTO last_id FROM web_quota_candidate.attempt;
  IF c.observed_through > last_id OR EXISTS (
    SELECT 1 FROM web_quota_candidate.attempt WHERE reserved_at > n
  ) THEN RETURN NULL; END IF;
  SELECT count(*), count(*) FILTER (WHERE client=p_client),
    count(*) FILTER (WHERE reserved_at > n-interval '60 seconds'),
    count(*) FILTER (WHERE client='web' AND reserved_at > n-interval '60 seconds'),
    count(*) FILTER (WHERE id>c.observed_through)
    INTO total_n,client_n,minute_n,web_minute_n,unobserved_n
    FROM web_quota_candidate.attempt WHERE reserved_at >= start_utc;
  IF total_n>=6000 OR client_n>=(CASE WHEN p_client='web' THEN 1500 ELSE 4500 END) OR
     c.daily_remaining-unobserved_n<=1500 OR
     minute_n>=least(240,c.minute_limit) OR
     c.minute_remaining-unobserved_n<=0 OR
     (p_client='web' AND web_minute_n>=6) THEN RETURN NULL; END IF;
  INSERT INTO web_quota_candidate.attempt(client,reserved_at) VALUES(p_client,n)
    RETURNING id INTO granted;
  RETURN granted;
END;
$$;
REVOKE ALL ON FUNCTION web_quota_candidate.reserve(text) FROM PUBLIC;
-- Completion is single-use, never deletes or refunds a reservation.
CREATE FUNCTION web_quota_candidate.finish(p_id bigint,p_ok boolean) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path = pg_catalog, web_quota_candidate
AS $finish$
BEGIN
  IF p_id IS NULL OR p_ok IS NULL THEN RETURN false; END IF;
  PERFORM 1 FROM web_quota_candidate.control WHERE singleton FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE web_quota_candidate.attempt SET completed_at=clock_timestamp(),outcome=p_ok
    WHERE id=p_id AND completed_at IS NULL;
  RETURN FOUND;
END;
$finish$;
REVOKE ALL ON FUNCTION web_quota_candidate.finish(bigint,boolean) FROM PUBLIC;
-- W29F: conservative same-day observation update; trusted server input only.
-- Cannot bootstrap coverage, advance the acknowledged watermark, refund an
-- attempt, or authorize a new day. A separate verified reconciler is needed.
CREATE FUNCTION web_quota_candidate.observe(
  p_at timestamptz,p_daily_limit integer,p_daily_remaining integer,
  p_minute_limit integer,p_minute_remaining integer
) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path = pg_catalog, web_quota_candidate
AS $observe$
DECLARE
  c web_quota_candidate.control%ROWTYPE;
  n timestamptz;
  start_utc timestamptz;
BEGIN
  SELECT * INTO c FROM web_quota_candidate.control WHERE singleton FOR UPDATE;
  n := clock_timestamp();
  start_utc := date_trunc('day', n AT TIME ZONE 'UTC') AT TIME ZONE 'UTC';
  IF NOT FOUND OR c.coverage_verified IS DISTINCT FROM true OR
    c.observed_at IS NULL OR c.observed_at < start_utc OR c.observed_at > n OR
    p_at IS NULL OR p_at < start_utc OR p_at > n OR
    n-p_at > interval '15 seconds' OR p_at <= c.observed_at THEN
    RETURN false;
  END IF;
  -- A newer inconsistent observation quarantines the candidate. A stale
  -- observation cannot supersede a newer accepted one.
  IF p_daily_limit IS DISTINCT FROM 7500 OR c.daily_limit IS DISTINCT FROM 7500 OR
    c.daily_remaining IS NULL OR p_daily_remaining IS NULL OR
    p_daily_remaining < 0 OR p_daily_remaining > p_daily_limit OR
    p_daily_remaining > c.daily_remaining OR
    p_minute_limit IS NULL OR p_minute_limit < 1 OR
    p_minute_remaining IS NULL OR p_minute_remaining < 0 OR
    p_minute_remaining > p_minute_limit THEN
    UPDATE web_quota_candidate.control SET coverage_verified=false WHERE singleton;
    RETURN false;
  END IF;
  UPDATE web_quota_candidate.control SET observed_at=p_at,
    daily_limit=p_daily_limit,daily_remaining=p_daily_remaining,
    minute_limit=p_minute_limit,minute_remaining=p_minute_remaining
    WHERE singleton;
  RETURN true;
END;
$observe$;
REVOKE ALL ON FUNCTION web_quota_candidate.observe(timestamptz,integer,integer,integer,integer) FROM PUBLIC;
COMMIT;
