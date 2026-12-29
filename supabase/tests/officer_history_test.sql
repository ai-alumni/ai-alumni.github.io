-- 역대 회장단 시험 (officers_test.sql 뒤에 이어서 실행). a 관리자, 171 회원
reset role;
select pg_temp.as_user(null);
insert into public.roster (name, cohort) values ('사기회장', 4), ('오기회장', 5);
delete from public.officers;
insert into public.officers (roster_id, position) select id, '회장' from public.roster where name = '사기회장';
\i ../migrations/0018_officer_history.sql
\i ../migrations/0018_officer_history.sql
\i ../migrations/0019_officer_operations.sql
\i ../migrations/0019_officer_operations.sql
select pg_temp.check((select array_agg(cohort || coalesce(label, '') || is_current order by cohort) from public.officer_terms) = '{1false,2false,3false,4제4대true}', '지금 회장단이 옮겨지고 1~3기 자리가 생김');
select pg_temp.check((select count(*) from public.officers o join public.officer_terms t on t.id = o.term_id and t.is_current) = 1, '지금 임원이 옮겨짐');
set role authenticated;

select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.expect_error($$select public.start_officer_term(5::smallint)$$, '회원이 새 회장단 시작');
select pg_temp.expect_error($$select public.remove_officer_term((select id from public.officer_terms where cohort = 1))$$, '회원이 회장단 지우기');
select pg_temp.expect_error($$insert into public.officer_terms (cohort) values (1)$$, '회원이 지난 회장단 넣기');

select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_error($$select public.remove_officer_term((select id from public.officer_terms where is_current))$$, '사람이 있는 지금 회장단 지우기');
select pg_temp.expect_error($$insert into public.officer_terms (cohort, is_current) values (1, true)$$, '지금 회장단을 표에 직접 넣기');
select pg_temp.expect_error($$update public.officer_terms set is_current = false$$, '지금 회장단 표시를 직접 고치기');
select public.start_officer_term(5::smallint, ' ');
insert into public.officers (term_id, roster_id, position) select t.id, r.id, '회장' from public.officer_terms t, public.roster r where t.is_current and r.name = '오기회장';
update public.officer_terms set label = '제3대' where cohort = 3;
insert into public.officer_terms (cohort, label) values (2, '두 번째 임기');
insert into public.officers (term_id, name, position, section) select id, '명단밖회장', '회장', '고문' from public.officer_terms where cohort = 3;
select pg_temp.expect_error($$insert into public.officers (term_id, name, roster_id, position) select t.id, '둘다', r.id, '감사' from public.officer_terms t, public.roster r where t.is_current and r.name = '오기회장'$$, '명단과 이름을 함께 넣기');
select pg_temp.expect_error($$insert into public.officers (term_id, name, position, section) select id, '잘못', '감사', '없는구분' from public.officer_terms where is_current$$, '없는 구분');
select pg_temp.check((select section from public.officer_list() where name = '명단밖회장') = '고문' and (select section from public.officer_list() where name = '사기회장') = '회장단', '구분은 적은 대로, 적지 않으면 회장단');
insert into public.officers (term_id, name, position, section) select id, '운영이사님', '운영이사', '운영부' from public.officer_terms where is_current;
select pg_temp.check((select section from public.officer_list() where name = '운영이사님') = '운영부', '운영부 구분');
delete from public.officers where name = '운영이사님';
select pg_temp.expect_error($$insert into public.officers (name, position) values ('기없음', '감사')$$, '기 없이 넣기');

select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check((select string_agg(t.cohort || l.name || t.is_current, ',' order by t.cohort) from public.officer_list() l join public.officer_terms t on t.id = l.term_id)
  = '3명단밖회장false,4사기회장false,5오기회장true', '회원이 지금과 지난 회장단을 모두 봄');
select pg_temp.check((select label is null from public.officer_terms where is_current), '빈 임기는 비워 둠');

-- 잘못 시작했을 때 되돌리기, 지난 회장단 지우기
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.start_officer_term(6::smallint);
select public.remove_officer_term((select id from public.officer_terms where is_current));
select pg_temp.check((select cohort = 5 and ended_at is null from public.officer_terms where is_current), '빈 회장단을 지우면 바로 앞 회장단이 돌아옴');
select public.remove_officer_term((select id from public.officer_terms where cohort = 3));
select pg_temp.check((select count(*) from public.officer_terms where cohort = 3) = 0 and (select count(*) from public.officer_list()) = 2, '지난 회장단을 지우면 그 임원만 사라짐');
reset role;
set role anon;
select pg_temp.expect_error($$select * from public.officer_terms$$, '로그인 없이 역대 회장단 보기');
select pg_temp.expect_error($$select * from public.officer_list()$$, '로그인 없이 역대 임원 보기');
reset role;
select pg_temp.as_user(null);
\echo OFFICER HISTORY TESTS PASSED
