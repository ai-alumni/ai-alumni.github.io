import { Link } from 'react-router-dom'
import { OfficerTerms } from '../components/OfficerTerms'
import { officerCohort } from '../lib/format'
import { Avatar } from '../components/ui'

/** 총동문회 고문과 자문교수. 관리자 → 회장단에서 구분을 고문으로 넣은 분이에요. */
export function Advisers() {
  return (
    <OfficerTerms title="총동문회 고문" empty="고문 명단을 준비하고 있어요." pick={(o) => o.section === '고문'}>
      {(list, t) => (
        <ul className="m-0 p-0 list-none grid gap-3 md:grid-cols-2 lg:grid-cols-3">
          {list.map((o) => {
            const card = (
              <article className={`bg-paper rounded-[16px] p-4 md:p-5 flex items-center gap-4 h-full ${o.member_id ? 'hover:bg-sand transition' : ''}`}>
                <Avatar name={o.name} path={o.photo_path} size={72} />
                <div className="flex-1 min-w-0">
                  <div className="text-sm font-bold text-ink-soft">{o.position}</div>
                  <div className="font-bold text-[19px]">{o.name}</div>
                  <div className="text-sm text-muted">{officerCohort(o, t)}</div>
                </div>
              </article>
            )
            return <li key={o.id}>{o.member_id ? <Link to={`/members/${o.member_id}`} className="no-underline text-ink hover:text-ink block h-full">{card}</Link> : card}</li>
          })}
        </ul>
      )}
    </OfficerTerms>
  )
}
