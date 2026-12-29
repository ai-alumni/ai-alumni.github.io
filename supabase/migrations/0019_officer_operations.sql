-- =====================================================================
-- 0019 회장단 구분에 운영부 더하기
-- 0018 뒤에 SQL Editor 에서 실행하세요. 새 화면을 배포하기 전에 먼저 실행하고, 여러 번 실행해도 괜찮아요.
-- 구분 목록은 src/lib/types.ts 의 OFFICER_SECTIONS 와 같아야 해요.
-- =====================================================================
alter table public.officers drop constraint if exists officers_section_check;
alter table public.officers add constraint officers_section_check
  check (section in ('회장단', '운영부', '고문', '분과', '동호회', '기수 대표'));
