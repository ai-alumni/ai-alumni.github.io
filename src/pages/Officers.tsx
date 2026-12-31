import { OfficerTerms } from '../components/OfficerTerms'
import { OrgChart } from '../components/OrgChart'

/** 총동문회 회장단 조직도. 관리자 → 회장단에서 고쳐요. 고문은 고문 탭에서 따로 봐요. */
export function Officers() {
  return (
    <OfficerTerms title="총동문회 회장단" empty="회장단 명단을 준비하고 있어요." pick={(o) => o.section !== '고문'}>
      {(list, t) => <OrgChart list={list} t={t} />}
    </OfficerTerms>
  )
}
