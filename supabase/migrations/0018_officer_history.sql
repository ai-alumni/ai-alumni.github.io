-- =====================================================================
-- 0018 역대 회장단
-- - 한 줄뿐이던 officer_term 을 기별 표 officer_terms 로 바꾸고, officers 를 그 기에 묶어요.
-- - 새 회장단을 시작하면 지금 회장단은 지난 회장단으로 남아요.
-- - 예전 회장단도 직접 넣을 수 있고, 명단에 없는 분은 이름만 적어요(name).
-- - 탈퇴했거나 미리 보기를 숨긴 분은 지난 회장단에서도 동문에게 보이지 않아요.
-- 0017 뒤에 SQL Editor 에서 실행하고, 바로 새 화면을 배포하세요(그 사이에는 회장단 탭만 열리지 않아요).
-- 이 파일은 여러 번 실행해도 괜찮아요. 이 뒤에 0017 을 다시 실행하지는 마세요.
-- =====================================================================

create table if not exists public.officer_terms (
  id          bigint generated always as identity primary key,
  cohort      smallint not null check (cohort between 1 and 99),
  label       text check (char_length(label) <= 60),     -- 임기 (예: 제4대, 2027년 1월 ~ 12월)
  is_current  boolean not null default false,
  ended_at    timestamptz                                -- 다음 회장단이 시작된 시각. 직접 넣은 예전 회장단은 비어 있어요
);
create unique index if not exists officer_terms_one_current on public.officer_terms (is_current) where is_current;

alter table public.officers add column if not exists term_id bigint references public.officer_terms (id) on delete cascade;
alter table public.officers add column if not exists name text check (char_length(trim(name)) between 1 and 40);
alter table public.officers add column if not exists section text not null default '회장단'
  check (section in ('회장단', '고문', '분과', '동호회', '기수 대표'));   -- src/lib/types.ts 의 OFFICER_SECTIONS 와 같아야 해요
do $$ begin
  if to_regclass('public.officer_term') is not null then
    insert into public.officer_terms (cohort, label, is_current) select cohort, label, true from public.officer_term;
    -- 앞선 기수의 자리를 미리 만들어 둬요. 사람을 넣기 전에는 동문에게 보이지 않아요.
    insert into public.officer_terms (cohort) select generate_series(1, cohort - 1) from public.officer_term;
    update public.officers set term_id = (select id from public.officer_terms where is_current) where term_id is null;
    drop table public.officer_term;
  end if;
end $$;
alter table public.officers alter column term_id set not null;
create index if not exists officers_term on public.officers (term_id);
-- 명단 줄, 회원, 직접 적은 이름 가운데 하나만
alter table public.officers drop constraint if exists officers_check;
alter table public.officers drop constraint if exists officers_one_person;
alter table public.officers add constraint officers_one_person check (num_nonnulls(roster_id, member_id, name) = 1);

alter table public.officer_terms enable row level security;
drop policy if exists officer_terms_read on public.officer_terms;
create policy officer_terms_read on public.officer_terms for select to authenticated using (public.is_approved());
drop policy if exists officer_terms_insert on public.officer_terms;
create policy officer_terms_insert on public.officer_terms for insert to authenticated with check (public.is_admin());
drop policy if exists officer_terms_update on public.officer_terms;
create policy officer_terms_update on public.officer_terms for update to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.officer_terms from anon, authenticated;
-- 지금 회장단을 바꾸거나 지우는 일은 아래 함수로만 해요.
grant select, insert (cohort, label), update (cohort, label) on public.officer_terms to authenticated;

-- 모든 기의 회장단. visible 이 거짓인 줄(탈퇴, 숨김, 정지)은 관리자에게만 와요.
drop function if exists public.officer_list();
create function public.officer_list()
returns table (id bigint, term_id bigint, section text, "position" text, sort_order int, name text, cohort smallint, programs jsonb, photo_path text, member_id uuid, visible boolean)
language sql stable security definer set search_path = public as $$
  with o as (
    select o.id, o.term_id, o.section, o.position, o.sort_order, o.roster_id, coalesce(o.name, r.name) as typed_name, r.cohort as roster_cohort,
           coalesce(o.member_id, r.claimed_by) as mid, coalesce(r.preview_hidden, false) as hidden
      from public.officers o left join public.roster r on r.id = o.roster_id
  )
  select o.id, o.term_id, o.section, o.position, o.sort_order, coalesce(m.name, o.typed_name), coalesce(m.cohort, o.roster_cohort),
         coalesce((select jsonb_agg(jsonb_build_object('cohort', e.cohort, 'degree', e.degree) order by e.cohort, e.degree)
                     from public.enrollments e
                    where case when m.id is not null then e.member_id = m.id else e.roster_id = o.roster_id end), '[]'::jsonb),
         case when m.id is not null then m.photo_path else pf.photo_path end,
         m.id, v.visible
    from o
    left join public.members m on m.id = o.mid
    left join public.roster_prefill pf on pf.roster_id = o.roster_id
    cross join lateral (select case when m.id is not null then m.status = 'approved' else not o.hidden end as visible) v
   where public.is_approved() and (v.visible or public.is_admin())
   order by o.sort_order, o.id;
$$;
revoke execute on function public.officer_list() from public, anon;
grant execute on function public.officer_list() to authenticated;

-- 관리자: 새 회장단 시작. 지금 회장단은 지난 회장단이 돼요.
create or replace function public.start_officer_term(p_cohort smallint, p_label text default null) returns bigint
language plpgsql security definer set search_path = public as $$
declare new_id bigint;
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  update public.officer_terms set is_current = false, ended_at = now() where is_current;
  insert into public.officer_terms (cohort, label, is_current) values (p_cohort, nullif(trim(p_label), ''), true) returning id into new_id;
  perform public.log_admin('start_officer_term', new_id::text, jsonb_build_object('cohort', p_cohort));
  return new_id;
end $$;
revoke execute on function public.start_officer_term(smallint, text) from public, anon;
grant execute on function public.start_officer_term(smallint, text) to authenticated;

-- 관리자: 회장단 한 기 지우기. 지금 회장단은 비어 있을 때만 지울 수 있고, 바로 앞 회장단이 다시 지금 회장단이 돼요(잘못 시작했을 때).
create or replace function public.remove_officer_term(p_term bigint) returns void
language plpgsql security definer set search_path = public as $$
declare t public.officer_terms%rowtype; prev bigint;
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  select * into t from public.officer_terms where id = p_term for update;
  if not found then raise exception '이미 지워진 회장단이에요'; end if;
  if t.is_current then
    if exists (select 1 from public.officers where term_id = p_term) then raise exception '먼저 이 회장단의 사람을 모두 빼 주세요'; end if;
    select id into prev from public.officer_terms where ended_at is not null order by ended_at desc, id desc limit 1;
    if prev is null then raise exception '되돌아갈 지난 회장단이 없어요'; end if;
  end if;
  delete from public.officer_terms where id = p_term;
  if prev is not null then update public.officer_terms set is_current = true, ended_at = null where id = prev; end if;
  perform public.log_admin('remove_officer_term', p_term::text, jsonb_build_object('cohort', t.cohort));
end $$;
revoke execute on function public.remove_officer_term(bigint) from public, anon;
grant execute on function public.remove_officer_term(bigint) to authenticated;
