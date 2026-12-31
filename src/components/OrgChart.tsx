import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { officerCohort, repOf } from '../lib/format'
import type { Officer, OfficerSection, OfficerTerm } from '../lib/types'
import { Avatar } from './ui'

function Person({ o, t, position, size = 56, row = false }: { o: Officer; t: OfficerTerm; position?: string; size?: number; row?: boolean }) {
  const cls = `flex items-center rounded-[12px] p-2 text-ink ${row ? 'gap-3 text-left' : 'flex-col gap-1.5 text-center'}`
  const body = (
    <>
      <Avatar name={o.name} path={o.photo_path} size={size} />
      <span className="min-w-0 flex flex-col break-keep">
        {position && <span className="text-sm text-ink-soft">{position}</span>}
        <span className={`font-bold ${size > 70 ? 'text-[19px]' : 'text-base'}`}>{o.name}</span>
        <span className="text-[13px] text-muted">{officerCohort(o, t)}</span>
      </span>
    </>
  )
  return o.member_id
    ? <Link to={`/members/${o.member_id}`} className={`${cls} no-underline hover:text-ink hover:bg-sand`}>{body}</Link>
    : <div className={cls}>{body}</div>
}

function Box({ title, top = false, className = '', children }: { title: string; top?: boolean; className?: string; children: ReactNode }) {
  return (
    <section aria-label={title} className={`rounded-[16px] overflow-hidden bg-paper ${className}`}>
      <h2 className={`m-0 px-3 py-2 text-center text-[15px] ${top ? 'bg-night text-white' : 'bg-segment text-ink'}`}>{title}</h2>
      <div className="p-2 flex flex-wrap justify-center gap-x-3 gap-y-1">{children}</div>
    </section>
  )
}

const Line = ({ className = 'h-6' }: { className?: string }) => <div aria-hidden="true" className={`w-0.5 mx-auto bg-line-strong ${className}`} />

/** 운영부, 분과, 동호회: 한 줄에 한 분씩 */
function Panel({ section, list, t }: { section: OfficerSection; list: Officer[]; t: OfficerTerm }) {
  const people = list.filter((o) => o.section === section)
  if (!people.length) return null
  return (
    <Box title={section}>
      <div className="w-full">{people.map((o) => <Person key={o.id} o={o} t={t} position={o.position} size={48} row />)}</div>
    </Box>
  )
}

/** 회장단 한 기의 조직도. 구분과 직책 글자로 자리를 정해서, 관리자가 명단을 고치면 조직도도 따라 바뀌어요. */
export function OrgChart({ list, t }: { list: Officer[]; t: OfficerTerm }) {
  const board = list.filter((o) => o.section === '회장단')
  const audit = board.filter((o) => o.position === '감사')
  // 위에서부터 회장, 수석부회장, 부회장, 나머지(사무국장 등). 나머지는 직책마다 한 칸이에요.
  const rank = (o: Officer) => ['회장', '총동문회장'].includes(o.position) ? 0 : o.position === '수석부회장' ? 1 : o.position === '부회장' ? 2 : 3
  const tiers = [0, 1, 2, 3].map((r) => {
    const boxes = new Map<string, Officer[]>()
    for (const o of board) if (o.position !== '감사' && rank(o) === r) boxes.set(o.position, [...(boxes.get(o.position) ?? []), o])
    return [...boxes]
  }).filter((x) => x.length > 0)
  const reps = new Map<string, Officer[]>()
  for (const o of list) if (o.section === '기수 대표') {
    const k = repOf(o) ? `${repOf(o)![1]}기` : '그 밖의 대표'
    reps.set(k, [...(reps.get(k) ?? []), o])
  }
  const cohorts = [...reps].sort(([a], [b]) => (parseInt(a) || 99) - (parseInt(b) || 99))
  const has = (s: OfficerSection) => list.some((o) => o.section === s)
  const staff = has('운영부') || has('분과')
  const last = tiers.length - 1

  const tier = (boxes: [string, Officer[]][], i: number) => (
    <div key={i}>
      {i > 0 && <Line />}
      <div className="flex flex-wrap justify-center gap-3">
        {boxes.map(([title, people]) => (
          <Box key={title} title={title} top={i === 0} className="w-full max-w-[320px]">
            {people.map((o) => <Person key={o.id} o={o} t={t} size={i === 0 ? 88 : 64} />)}
          </Box>
        ))}
      </div>
    </div>
  )

  return (
    <div>
      {/* 넓은 화면: 가운데 줄기, 왼쪽 동호회, 오른쪽 운영부·분과. 좁은 화면: 위에서 아래로 */}
      <div className="lg:grid lg:grid-cols-[minmax(0,1fr)_320px_minmax(0,1fr)]">
        <div className="lg:col-start-2 lg:row-start-1">{tiers.slice(0, last).map(tier)}</div>
        <div className="lg:col-start-2 lg:row-start-2 flex flex-col">
          {last >= 0 && tier(tiers[last], last)}
          {(staff || cohorts.length > 0) && <Line className={`h-6 ${cohorts.length ? 'lg:h-auto lg:grow' : 'lg:hidden'}`} />}
        </div>
        {staff && (
          <div className="lg:col-start-3 lg:row-start-2 lg:pt-6 lg:flex lg:items-start">
            <div aria-hidden="true" className="hidden lg:block h-0.5 grow min-w-5 mt-[18px] bg-line-strong" />
            <div className="w-full max-w-[320px] mx-auto lg:mx-0 lg:w-[300px] lg:shrink-0 flex flex-col gap-3">
              <Panel section="운영부" list={list} t={t} />
              <Panel section="분과" list={list} t={t} />
            </div>
          </div>
        )}
        {staff && cohorts.length > 0 && <Line className="h-6 lg:hidden" />}
        {audit.length > 0 && (
          <div className="mt-6 lg:mt-0 lg:col-start-1 lg:row-start-1 lg:pr-10">
            <Box title="감사" className="w-full max-w-[320px] mx-auto lg:mx-0">{audit.map((o) => <Person key={o.id} o={o} t={t} size={64} />)}</Box>
          </div>
        )}
        {has('동호회') && (
          <div className="hidden lg:block lg:col-start-1 lg:row-start-2 lg:pt-6"><div className="w-[300px]"><Panel section="동호회" list={list} t={t} /></div></div>
        )}
      </div>
      {cohorts.length > 0 && (
        <>
          <Line className="hidden lg:block h-6" />
          <div className="grid gap-3 grid-cols-2 lg:gap-0 lg:grid-flow-col lg:grid-cols-none lg:auto-cols-fr">
            {cohorts.map(([k, people], i) => (
              <div key={k} className="relative lg:px-1.5 lg:pt-6">
                {/* 가지: 첫 칸과 끝 칸은 가운데까지만 그어요 */}
                {cohorts.length > 1 && <span aria-hidden="true" className={`hidden lg:block absolute top-0 h-0.5 bg-line-strong ${i === 0 ? 'left-1/2 right-0' : i === cohorts.length - 1 ? 'left-0 right-1/2' : 'inset-x-0'}`} />}
                <span aria-hidden="true" className="hidden lg:block absolute top-0 left-1/2 -translate-x-1/2 w-0.5 h-6 bg-line-strong" />
                <Box title={k} className="h-full max-w-[320px] mx-auto">
                  {people.map((o) => <Person key={o.id} o={o} t={t} position={repOf(o)?.[2] || o.position} />)}
                </Box>
              </div>
            ))}
          </div>
        </>
      )}
      {has('동호회') && <div className="lg:hidden mt-6 max-w-[320px] mx-auto"><Panel section="동호회" list={list} t={t} /></div>}
    </div>
  )
}
