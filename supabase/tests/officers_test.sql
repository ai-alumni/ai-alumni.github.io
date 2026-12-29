-- 회장단 시험 (phone_sms_test.sql 뒤에 이어서 실행). 사람: a 관리자, c·d 회원
reset role;
select pg_temp.as_user(null);
\i ../migrations/0017_officers.sql
\i ../migrations/0017_officers.sql
update public.members set status = 'approved', role = 'admin' where id = '00000000-0000-0000-0000-00000000000a';
insert into public.roster (name, cohort) values ('회장님', 4), ('숨긴분', 4);
update public.roster set preview_hidden = true where name = '숨긴분';
insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-000000000171', 'o1@ex.com', now()), ('00000000-0000-0000-0000-000000000172', 'o2@ex.com', now()),
  ('00000000-0000-0000-0000-000000000173', 'o3@ex.com', now());
insert into public.members (id, name, cohort, email, status) values
  ('00000000-0000-0000-0000-000000000171', '보는회원', 2, 'o1@ex.com', 'approved'),
  ('00000000-0000-0000-0000-000000000172', '대기회원', 2, 'o2@ex.com', 'pending'),
  ('00000000-0000-0000-0000-000000000173', '명단없는부회장', 4, 'o3@ex.com', 'approved')
  on conflict (id) do update set name = excluded.name, cohort = excluded.cohort, status = excluded.status;
set role authenticated;

select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into public.officers (roster_id, position, sort_order) select id, '회장', 1 from public.roster where name = '회장님';
insert into public.officers (roster_id, position, sort_order) select id, '총무', 3 from public.roster where name = '숨긴분';
insert into public.officers (member_id, position, sort_order) values ('00000000-0000-0000-0000-000000000173', '부회장', 2);
select pg_temp.expect_error($$insert into public.officers (position) values ('감사')$$, '사람 없이 직책만 넣기');
update public.officer_term set label = '제4대';
select pg_temp.check((select array_agg(position || ':' || visible) from public.officer_list()) = '{회장:true,부회장:true,총무:false}', '관리자는 숨긴 분도 봄');

select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check((select array_agg(name) from public.officer_list()) = '{회장님,명단없는부회장}', '회원은 순서대로, 숨긴 분은 빼고 봄');
select pg_temp.check((select cohort = 4 and label = '제4대' from public.officer_term), '맡은 기수와 임기');
select pg_temp.check((select count(*) from public.officers) = 0, '회원은 표를 직접 못 봄');
select pg_temp.expect_error($$insert into public.officers (member_id, position) values (auth.uid(), '회장')$$, '회원이 자기를 회장으로 넣기');
update public.officer_term set cohort = 2;
delete from public.officers;
select pg_temp.check((select cohort from public.officer_term) = 4 and (select count(*) from public.officer_list()) = 2, '회원은 고치거나 지우지 못함');

select pg_temp.as_user('00000000-0000-0000-0000-000000000172');
select pg_temp.check((select count(*) from public.officer_list()) = 0 and (select count(*) from public.officer_term) = 0, '승인 전에는 안 보임');
reset role;
set role anon;
select pg_temp.expect_error($$select * from public.officer_list()$$, '로그인 없이 회장단 보기');
select pg_temp.expect_error($$select * from public.officer_term$$, '로그인 없이 임기 보기');
reset role;

-- 가입하면 프로필을 따라가고, 탈퇴하면 빠져요
update public.roster set claimed_by = '00000000-0000-0000-0000-000000000172' where name = '회장님';
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check((select count(*) from public.officer_list() where position = '회장') = 0, '승인 전 계정에 연결되면 숨김');
select pg_temp.as_user(null);
update public.members set status = 'approved' where id = '00000000-0000-0000-0000-000000000172';
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check((select member_id from public.officer_list() where position = '회장') = '00000000-0000-0000-0000-000000000172', '가입하면 프로필로 이어짐');
select pg_temp.as_user('00000000-0000-0000-0000-000000000172');
select public.withdraw_self();
select pg_temp.as_user('00000000-0000-0000-0000-000000000173');
select public.withdraw_self();
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.check((select count(*) from public.officer_list()) = 0, '탈퇴하면 회장단에서 빠짐');
select pg_temp.as_user(null);
\echo OFFICERS TESTS PASSED
