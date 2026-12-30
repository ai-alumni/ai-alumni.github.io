#!/bin/sh
# 로컬 PostgreSQL(16+)에서 스키마와 보안 규칙을 시험합니다. 사용법: sh supabase/tests/run.sh
set -e
cd "$(dirname "$0")"
DB=alumni_test
dropdb --if-exists $DB; createdb $DB
psql -q -v ON_ERROR_STOP=1 -d $DB -f stubs.sql -f ../migrations/0001_init.sql -f security_test.sql -f faculty_test.sql -f legal_test.sql -f prefill_test.sql -f preview_test.sql -f notify_test.sql -f group_test.sql -f scope_test.sql -f enrollment_test.sql -f fixes_test.sql -f cohort_room_test.sql -f withdraw_test.sql -f group_close_test.sql -f roster_cohort_test.sql -f same_person_test.sql -f phone_sms_test.sql -f officers_test.sql -f officer_history_test.sql -f officer_events_test.sql -f event_positions_test.sql 2>&1 | grep -E "PASS|FAIL|ERROR|ALL TESTS|FACULTY|LEGAL|PREFILL|PREVIEW|NOTIFY|GROUP|SCOPE|ENROLLMENT|FIXES|COHORT ROOM|WITHDRAW|ROSTER COHORT|SAME PERSON|PHONE SMS|OFFICER|EVENT POSITIONS"
