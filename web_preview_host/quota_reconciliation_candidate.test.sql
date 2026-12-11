-- W29F: disposable database only, simulated server observations.
TRUNCATE web_quota_candidate.attempt RESTART IDENTITY;
UPDATE web_quota_candidate.control SET coverage_verified=false,
 observed_at=clock_timestamp()-interval '1 second', daily_limit=7500,
 daily_remaining=1503,minute_limit=300,minute_remaining=300,observed_through=0;
DO $test$
BEGIN
 IF web_quota_candidate.observe(clock_timestamp(),7500,1503,300,300) THEN
   RAISE EXCEPTION 'Observation must not activate coverage';
 END IF;
END;
$test$;
UPDATE web_quota_candidate.control SET coverage_verified=true;
DO $test$
DECLARE
  first_id bigint;
  accepted_at timestamptz;
BEGIN
 first_id:=web_quota_candidate.reserve('web');
 IF first_id IS NULL THEN RAISE EXCEPTION 'Expected first reservation'; END IF;
 -- No finish call: simulate a crash / uncertain upstream attempt.
 IF NOT web_quota_candidate.observe(clock_timestamp(),7500,1502,300,299) THEN
   RAISE EXCEPTION 'Expected valid observation';
 END IF;
 SELECT observed_at INTO accepted_at FROM web_quota_candidate.control WHERE singleton;
 IF web_quota_candidate.observe(accepted_at,7500,1503,300,300) OR
    web_quota_candidate.observe(clock_timestamp()+interval '1 hour',7500,1503,300,300) OR
    web_quota_candidate.observe(clock_timestamp()-interval '16 seconds',7500,1503,300,300) THEN
   RAISE EXCEPTION 'Replay, future or stale observation accepted';
 END IF;
 IF (SELECT observed_through FROM web_quota_candidate.control WHERE singleton)<>0 THEN
   RAISE EXCEPTION 'Uncertain reservation incorrectly acknowledged';
 END IF;
 IF web_quota_candidate.reserve('ios') IS NULL THEN
   RAISE EXCEPTION 'Expected conservative final slot';
 END IF;
 IF web_quota_candidate.reserve('web') IS NOT NULL THEN
   RAISE EXCEPTION 'Unobserved attempt was incorrectly refunded';
 END IF;
 IF web_quota_candidate.observe(clock_timestamp(),7500,1503,300,300) THEN
   RAISE EXCEPTION 'Increasing daily remaining accepted';
 END IF;
 IF (SELECT coverage_verified FROM web_quota_candidate.control WHERE singleton) OR
    web_quota_candidate.reserve('ios') IS NOT NULL THEN
   RAISE EXCEPTION 'Inconsistent observation failed to quarantine';
 END IF;
 IF (SELECT count(*) FROM web_quota_candidate.attempt)<>2 THEN
   RAISE EXCEPTION 'Reservation history changed';
 END IF;
END;
$test$;
UPDATE web_quota_candidate.control SET coverage_verified=true,
 observed_at=clock_timestamp()-interval '1 day';
DO $test$
BEGIN
 IF web_quota_candidate.observe(clock_timestamp(),7500,7500,300,300) OR
    web_quota_candidate.reserve('web') IS NOT NULL THEN
   RAISE EXCEPTION 'New day cannot inherit coverage';
 END IF;
END;
$test$;
