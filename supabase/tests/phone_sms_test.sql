-- 문자 인증 시험 (same_person_test.sql 뒤에 이어서 실행)
reset role;
\i ../migrations/0016_phone_sms.sql
\i ../migrations/0016_phone_sms.sql
insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000f' || i)::uuid, 'f' || i || '@ex.com' from generate_series(1, 3) i;
insert into public.roster (name, cohort, phone) values ('문자하나', 3, '01090000001'), ('문자둘', 3, '01090000002');
create function pg_temp.f(i int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-0000000000f' || i)::uuid $$;

-- 꺼져 있으면 0015 처럼 바로 승인
set role authenticated;
select pg_temp.as_user(pg_temp.f(1)); select public.bootstrap_member();
select public.submit_signup('문자둘', 3::smallint, true);
select pg_temp.check(not public.phone_sms_on() and pg_temp.vp('010-9000-0002') = 'approved', '설정이 없으면 바로 승인');

reset role;
insert into public.app_config (key, value) values ('phone_sms', '{"apiKey":"k","projectId":"p"}');
set role authenticated;
select pg_temp.as_user(pg_temp.f(3)); select public.bootstrap_member();
select public.submit_signup('문자하나', 3::smallint, true);
select pg_temp.as_user(pg_temp.f(2)); select public.bootstrap_member();
select public.submit_signup('문자 하나', 2::smallint, true);
select pg_temp.check(public.phone_sms_on(), '설정을 넣으면 켜짐');
select pg_temp.check(public.verify_roster_phone('010-9000-0009') = '{"result":"no"}', '틀린 번호에는 문자를 보내지 않음');
select pg_temp.check(public.verify_roster_phone('010-9000-0001') = '{"result":"sms","to":"+821090000001","config":{"apiKey":"k","projectId":"p"}}', '맞으면 문자를 보내게 함');
select pg_temp.check(pg_temp.st(auth.uid()) = 'pending', '문자 확인 전에는 승인하지 않음');
select pg_temp.expect_error($$select public.approve_verified_phone(auth.uid(), '01090000001')$$, '회원이 문자 확인을 건너뛰기');
select pg_temp.expect_error($$select public._check_roster_phone(auth.uid(), '01090000001')$$, '회원이 안쪽 함수 부르기');
select pg_temp.expect_error($$select * from public.app_config$$, '회원이 설정 표 보기');

reset role;
select pg_temp.as_user(null);
select pg_temp.check(public.approve_verified_phone(pg_temp.f(2), '+821090000009') ->> 'result' = 'no', '확인된 번호가 명단과 다르면 승인하지 않음');
select pg_temp.check(public.approve_verified_phone(pg_temp.f(2), '+821090000001') ->> 'result' = 'approved', '문자로 확인되면 승인');
select pg_temp.check((select status = 'approved' and verified_via = 'phone_sms' and cohort = 3 from public.members where id = pg_temp.f(2)), '확인 방법과 명단의 기수를 적음');
select pg_temp.check(public.approve_verified_phone(pg_temp.f(3), '+821090000001') = '{"result":"taken","email":"f***@ex.com"}', '이미 가입한 번호');
select pg_temp.expect_error($$select public.approve_verified_phone(pg_temp.f(2), '+821090000001')$$, '승인된 뒤 다시 확인');

-- 보내는 횟수 제한. 같은 분에게는 계정을 바꿔도 하루 5번(위에서 1번 보냄)
update public.roster set claimed_by = null where name = '문자하나';
select pg_temp.as_user(pg_temp.f(3));
select pg_temp.check((select array_agg(pg_temp.vp('01090000001')) from generate_series(1, 5)) = '{sms,sms,sms,sms,locked}', '같은 분에게 하루 5번까지');
update public.admin_logs set target = '-1' where action = 'phone_sms';
select pg_temp.check((select array_agg(pg_temp.vp('01090000001')) from generate_series(1, 2)) = '{sms,locked}', '한 계정은 하루 5번까지');
delete from public.admin_logs where action = 'phone_sms';
insert into public.admin_logs (action, target) select 'phone_sms', '-1' from generate_series(1, 100);
select pg_temp.check(pg_temp.vp('01090000001') = 'locked', '사이트 전체로 하루 100번까지');
select pg_temp.as_user(null);
delete from public.app_config where key = 'phone_sms';
\echo PHONE SMS TESTS PASSED
