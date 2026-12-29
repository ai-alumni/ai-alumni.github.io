-- =====================================================================
-- 0017 총동문회 회장단
-- - 맡은 기수와 임기는 officer_term 한 줄, 사람과 직책은 officers 에 둬요. 둘 다 관리자가 화면에서 고쳐요.
-- - 이름, 기수, 사진은 따로 적지 않고 명단·프로필에서 가져와요. 가입하거나 프로필을 고치면 저절로 따라가요.
-- - 탈퇴했거나 미리 보기를 숨긴 분은 동문에게 보이지 않아요.
-- 0016 뒤에, 새 화면을 배포하기 전에 SQL Editor 에서 한 번 실행하세요. 여러 번 실행해도 괜찮아요.
-- =====================================================================

create table if not exists public.officer_term (
  id      boolean primary key default true check (id),   -- 한 줄만
  cohort  smallint not null check (cohort between 1 and 99),
  label   text check (char_length(label) <= 60)          -- 임기 (예: 제4대, 2027년 1월 ~ 12월)
);
insert into public.officer_term (cohort) values (4) on conflict (id) do nothing;

create table if not exists public.officers (
  id          bigint generated always as identity primary key,
  -- 명단에 있으면 roster_id, 명단에 연결되지 않은 회원만 member_id
  roster_id   bigint references public.roster (id) on delete cascade,
  member_id   uuid references public.members (id) on delete cascade,
  position    text not null check (char_length(trim(position)) between 1 and 30),
  sort_order  int not null default 100,                  -- 작을수록 앞에
  created_at  timestamptz not null default now(),
  check (num_nonnulls(roster_id, member_id) = 1)
);

alter table public.officer_term enable row level security;
alter table public.officers enable row level security;

drop policy if exists officer_term_read on public.officer_term;
create policy officer_term_read on public.officer_term for select to authenticated using (public.is_approved());
drop policy if exists officer_term_update on public.officer_term;
create policy officer_term_update on public.officer_term for update to authenticated using (public.is_admin()) with check (public.is_admin());
-- 회원은 표를 직접 읽지 않고 아래 officer_list() 로만 봐요.
drop policy if exists officers_admin on public.officers;
create policy officers_admin on public.officers for all to authenticated using (public.is_admin()) with check (public.is_admin());

revoke all on public.officer_term, public.officers from anon, authenticated;
grant select, update on public.officer_term to authenticated;
grant select, insert, update, delete on public.officers to authenticated;

-- 회장단 목록. visible 이 거짓인 줄(탈퇴, 숨김, 정지)은 관리자에게만 와요.
create or replace function public.officer_list()
returns table (id bigint, "position" text, sort_order int, name text, cohort smallint, programs jsonb, photo_path text, member_id uuid, visible boolean)
language sql stable security definer set search_path = public as $$
  with o as (
    select o.id, o.position, o.sort_order, o.roster_id, r.name as roster_name, r.cohort as roster_cohort,
           coalesce(o.member_id, r.claimed_by) as mid, coalesce(r.preview_hidden, false) as hidden
      from public.officers o left join public.roster r on r.id = o.roster_id
  )
  select o.id, o.position, o.sort_order, coalesce(m.name, o.roster_name), coalesce(m.cohort, o.roster_cohort),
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
