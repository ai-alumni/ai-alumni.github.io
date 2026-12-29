import { useState } from 'react'
import { members, officers } from '../lib/api'
import { fmtPrograms } from '../lib/format'
import { COHORTS, type Officer, type OfficerTerm } from '../lib/types'
import { Avatar, Button, Card, Empty, ErrorText, Field, Input, Modal, Select, Spinner, Tag, useAsync } from '../components/ui'

const POSITIONS = ['회장', '수석부회장', '부회장', '사무총장', '사무국장', '총무', '재무', '감사', '고문', '이사']

/** 관리자: 총동문회를 맡은 기수, 임기, 회장단 사람과 직책 */
export function AdminOfficers() {
  const { data, loading, error, reload } = useAsync(async () => {
    const [term, list] = await Promise.all([officers.term(), officers.list()])
    return { term, list }
  }, [])
  const [editing, setEditing] = useState<Officer | 'new' | null>(null)
  if (!data) return loading ? <Spinner /> : <ErrorText error={error} />
  return (
    <div className="flex flex-col gap-4">
      <ErrorText error={error} />
      <TermForm term={data.term} onSaved={reload} />
      <Card className="flex flex-wrap items-center gap-3">
        <p className="m-0 flex-1 text-sm text-muted min-w-[240px]">승인된 동문이 <b>동문 찾기 → 회장단</b>에서 봐요. 이름과 사진은 명단과 프로필에서 저절로 와요. 직책은 본인에게 알리고 올려 주세요.</p>
        <Button onClick={() => setEditing('new')}>회장단 추가</Button>
      </Card>
      {data.list.length === 0 ? <Empty>아직 등록된 회장단이 없어요.</Empty> : (
        <div className="flex flex-col gap-2">
          {data.list.map((o) => (
            <Card key={o.id} className="flex items-center gap-3 py-3">
              <Avatar name={o.name} path={o.photo_path} size={44} />
              <div className="flex-1 min-w-0">
                <div className="font-bold">{o.position} {o.name}</div>
                <div className="text-sm text-muted">{fmtPrograms(o.programs, o.cohort)}{o.member_id ? '' : ', 가입 전'}</div>
                {!o.visible && <Tag>동문에게 안 보임</Tag>}
              </div>
              <Button variant="outline" size="sm" onClick={() => setEditing(o)}>수정</Button>
            </Card>
          ))}
        </div>
      )}
      {editing && (
        <OfficerForm initial={editing === 'new' ? null : editing} cohort={data.term.cohort}
          nextOrder={Math.max(0, ...data.list.map((o) => o.sort_order)) + 10}
          onClose={() => setEditing(null)} onSaved={() => { setEditing(null); reload() }} />
      )}
    </div>
  )
}

function TermForm({ term, onSaved }: { term: OfficerTerm; onSaved: () => void }) {
  const [cohort, setCohort] = useState(term.cohort)
  const [label, setLabel] = useState(term.label ?? '')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const changed = cohort !== term.cohort || label.trim() !== (term.label ?? '')
  async function save() {
    setBusy(true); setError(null)
    try { await officers.setTerm({ cohort, label: label.trim() || null }); onSaved() } catch (e) { setError(e) } finally { setBusy(false) }
  }
  return (
    <Card>
      <form className="flex flex-col md:flex-row md:items-end gap-3" onSubmit={(e) => { e.preventDefault(); save() }}>
        <Field label="맡은 기수">
          <Select value={cohort} onChange={(e) => setCohort(Number(e.target.value))}>
            {[...new Set([...COHORTS, term.cohort])].map((c) => <option key={c} value={c}>{c}기</option>)}
          </Select>
        </Field>
        <div className="flex-1"><Field label="임기 (선택)"><Input maxLength={60} value={label} placeholder="예: 2027년 1월 ~ 12월" onChange={(e) => setLabel(e.target.value)} /></Field></div>
        <Button disabled={busy || !changed}>저장</Button>
      </form>
      <ErrorText error={error} />
    </Card>
  )
}

function OfficerForm({ initial, cohort, nextOrder, onClose, onSaved }:
  { initial: Officer | null; cohort: number; nextOrder: number; onClose: () => void; onSaved: () => void }) {
  // 가입한 회원과 가입 전 명단을 한 목록으로. 회원은 명단 줄이 있으면 명단으로 저장해요(계정을 옮겨도 이어지게).
  const people = useAsync(async () => {
    if (initial) return []
    const [joined, waiting] = await Promise.all([members.directory(), members.rosterPreview()])
    return [
      ...joined.map((m) => ({ key: `m${m.id}`, name: m.name, cohort: m.cohort, programs: m.programs, joined: true })),
      ...waiting.map((p) => ({ key: `r${p.roster_id}`, name: p.name, cohort: p.cohort, programs: p.programs, joined: false })),
    ].sort((a, b) => a.name.localeCompare(b.name, 'ko'))
  }, [])
  const [inCohort, setInCohort] = useState(cohort)   // 0 이면 모든 기수
  const [who, setWho] = useState('')
  const [position, setPosition] = useState(initial?.position ?? '')
  const [order, setOrder] = useState(initial?.sort_order ?? nextOrder)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const options = (people.data ?? []).filter((p) => !inCohort || p.cohort === inCohort || p.programs?.some((x) => x.cohort === inCohort))

  async function run(fn: () => Promise<void>) {
    setBusy(true); setError(null)
    try { await fn(); onSaved() } catch (e) { setError(e); setBusy(false) }
  }
  const save = () => run(async () => {
    const row = { position: position.trim(), sort_order: order }
    if (initial) return officers.update(initial.id, row)
    const id = who.slice(1)
    const roster_id = who[0] === 'r' ? Number(id) : await officers.rosterIdOf(id)
    await officers.create({ ...row, roster_id, member_id: roster_id ? null : id })
  })

  return (
    <Modal open onClose={onClose} title={initial ? `${initial.name}님 직책 수정` : '회장단 추가'}>
      <form className="flex flex-col gap-4" onSubmit={(e) => { e.preventDefault(); save() }}>
        {!initial && (people.loading ? <Spinner /> : (
          <div className="grid grid-cols-[110px_1fr] gap-3">
            <Field label="기수">
              <Select value={inCohort} onChange={(e) => { setInCohort(Number(e.target.value)); setWho('') }}>
                <option value={0}>전체</option>
                {COHORTS.map((c) => <option key={c} value={c}>{c}기</option>)}
              </Select>
            </Field>
            <Field label="이름">
              <Select required value={who} onChange={(e) => setWho(e.target.value)}>
                <option value="">고르세요</option>
                {options.map((p) => <option key={p.key} value={p.key}>{p.name} ({fmtPrograms(p.programs, p.cohort)}{p.joined ? '' : ', 가입 전'})</option>)}
              </Select>
            </Field>
          </div>
        ))}
        <ErrorText error={people.error} />
        <Field label="직책" hint="목록에서 고르거나 직접 적어요.">
          <Input required maxLength={30} list="officer-positions" value={position} onChange={(e) => setPosition(e.target.value)} />
        </Field>
        <datalist id="officer-positions">{POSITIONS.map((p) => <option key={p} value={p} />)}</datalist>
        <Field label="보이는 순서" hint="숫자가 작을수록 앞에 보여요.">
          <Input type="number" className="max-w-28" value={order} onChange={(e) => setOrder(Number(e.target.value) || 0)} />
        </Field>
        <ErrorText error={error} />
        <div className="flex flex-wrap items-center gap-2">
          <Button disabled={busy || !position.trim() || (!initial && !who)}>{initial ? '저장' : '추가'}</Button>
          <Button type="button" variant="ghost" onClick={onClose}>취소</Button>
          <span className="flex-1" />
          {initial && (confirmDelete
            ? <Button type="button" variant="danger" size="sm" disabled={busy} onClick={() => run(() => officers.remove(initial.id))}>정말 빼기</Button>
            : <Button type="button" variant="outline" size="sm" onClick={() => setConfirmDelete(true)}>회장단에서 빼기</Button>)}
        </div>
      </form>
    </Modal>
  )
}
