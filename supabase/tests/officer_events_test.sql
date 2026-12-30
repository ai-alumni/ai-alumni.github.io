-- 현재 회장단의 전체 일정 시험 (officer_history_test.sql 뒤에 이어서 실행). a 관리자, 171 회원
reset role;
select pg_temp.as_user(null);
\i ../migrations/0020_officer_events.sql
\i ../migrations/0020_officer_events.sql
insert into public.events (title, starts_at, created_by) values ('관리자 전체 일정', now() + interval '1 day', '00000000-0000-0000-0000-00000000000a');
set role authenticated;

select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check(not public.is_current_officer(), '임원이 아닌 회원');
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('회원 전체', now(), auth.uid())$$, '임원이 아닌 회원의 전체 일정');

-- 지난 회장단에만 있으면 안 됨
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into public.officers (term_id, member_id, position) select id, '00000000-0000-0000-0000-000000000171', '총무' from public.officer_terms where cohort = 4;
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('지난 임원 전체', now(), auth.uid())$$, '지난 회장단의 전체 일정');

-- 지금 회장단이면 됨
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into public.officers (term_id, member_id, position) select id, '00000000-0000-0000-0000-000000000171', '총무' from public.officer_terms where is_current;
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check(public.is_current_officer(), '지금 회장단');
insert into public.events (title, starts_at, created_by) values ('임원 전체 일정', now() + interval '1 day', auth.uid());
update public.events set location = '강당' where title = '임원 전체 일정';
select pg_temp.check((select location from public.events where title = '임원 전체 일정' and cohort is null) = '강당', '지금 회장단이 전체 일정을 올리고 고침');
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('남의 이름', now(), '00000000-0000-0000-0000-00000000000a')$$, '남의 이름으로 전체 일정');
select pg_temp.expect_error($$insert into public.events (title, starts_at, cohort, created_by) values ('다른 기수', now(), 98, auth.uid())$$, '임원이 다른 기수 일정');
update public.events set title = '바꿈' where title = '관리자 전체 일정';
select pg_temp.check((select count(*) from public.events where title = '관리자 전체 일정') = 1, '임원이 남의 전체 일정은 못 고침');

-- 회장단이 바뀌면 권한도 끝남
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.start_officer_term(6::smallint);
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('임기 뒤', now(), auth.uid())$$, '임기가 끝난 뒤 전체 일정');
reset role;
set role anon;
select pg_temp.expect_error($$select public.is_current_officer()$$, '로그인 없이 임원 여부 확인');
reset role;
select pg_temp.as_user(null);
\echo OFFICER EVENTS TESTS PASSED
