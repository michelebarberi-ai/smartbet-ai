-- Disposable CI database only; simulated observations, never real account data.
DO $$
BEGIN
  IF web_quota_candidate.reserve('web') IS NOT NULL THEN
    RAISE EXCEPTION 'Default state must deny';
  END IF;
END $$;
UPDATE web_quota_candidate.control SET coverage_verified=true,
 observed_at=clock_timestamp(), daily_limit=7500,daily_remaining=1501,
 minute_limit=300,minute_remaining=300;
DO $$
BEGIN
  IF web_quota_candidate.reserve('other') IS NOT NULL OR
     web_quota_candidate.reserve(NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Unexpected client accepted';
  END IF;
  IF web_quota_candidate.reserve('web') IS NULL THEN
    RAISE EXCEPTION 'Expected last available request';
  END IF;
  IF web_quota_candidate.reserve('ios') IS NOT NULL THEN
    RAISE EXCEPTION 'Shared reserve breached';
  END IF;
END $$;
UPDATE web_quota_candidate.control SET observed_at=clock_timestamp()-interval '16 seconds',
 daily_remaining=7000;
DO $$
BEGIN
 IF web_quota_candidate.reserve('web') IS NOT NULL THEN RAISE EXCEPTION 'Stale observation accepted'; END IF;
END $$;
-- Reset only this disposable test schema's rows before the concurrency test.
TRUNCATE web_quota_candidate.attempt RESTART IDENTITY;
UPDATE web_quota_candidate.control SET observed_at=clock_timestamp(),
 daily_remaining=1501, observed_through=0;
