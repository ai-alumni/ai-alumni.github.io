import { useEffect, useRef } from 'react'
import { useBlocker } from 'react-router-dom'

const ask = () => window.confirm('저장하지 않은 내용이 사라져요. 이 화면에서 나갈까요?')

/** 저장하지 않은 내용이 있는 화면. 없으면 null */
let editing: { url: string; state: unknown; length: number; released: { current: boolean } } | null = null

const hasIdx = (state: unknown) => typeof (state as { idx?: unknown } | null)?.idx === 'number'
const path = (url: string) => new URL(url).hash.split('?')[0]

// 알림을 누르거나 주소를 직접 바꿔 생긴 방문 기록에는 라우터가 적는 idx 가 없어서, 그 기록을 오갈 때는 useBlocker 가 막지 못해요.
// 라우터보다 먼저 받아야 해서, App 이 라우터를 만들기 전에 이 파일을 불러올 때 등록해요.
window.addEventListener('popstate', (e) => {
  const page = editing
  if (!page || page.released.current || path(page.url) === path(window.location.href) || (hasIdx(page.state) && hasIdx(e.state))) return
  if (ask()) { page.released.current = true; return }
  e.stopImmediatePropagation()
  // 새 기록이 생겼으면(알림, 주소) 하나 뒤로 가고, 뒤로·앞으로 간 것이면 방향을 알 수 없어서 쓰던 화면을 다시 얹어요. 주소가 다 바뀐 다음에 해요.
  setTimeout(() => {
    const added = window.history.length > page.length
    page.length = window.history.length   // 막은 기록은 그대로 남아서, 다음에 또 새 기록으로 세지 않게 해요
    if (added) window.history.back()
    else window.history.pushState(page.state, '', page.url)
  })
})

/** 저장하지 않은 내용이 있을 때 다른 화면으로 가거나 창을 닫으면 먼저 물어봐요.
 * 저장이 끝나 화면을 옮기기 직전에는 돌려받은 함수를 불러 묻지 않게 해요. */
export function useUnsaved(dirty: boolean) {
  const released = useRef(false)
  const blocker = useBlocker(({ currentLocation, nextLocation }) =>
    dirty && !released.current && currentLocation.pathname !== nextLocation.pathname)

  useEffect(() => {
    if (blocker.state !== 'blocked') return
    if (ask()) blocker.proceed()
    else blocker.reset()
  }, [blocker])

  useEffect(() => {
    if (!dirty) return
    editing = { url: window.location.href, state: window.history.state, length: window.history.length, released }
    const unload = (e: BeforeUnloadEvent) => { if (!released.current) e.preventDefault() }
    window.addEventListener('beforeunload', unload)
    return () => { editing = null; window.removeEventListener('beforeunload', unload) }
  }, [dirty])

  return () => { released.current = true }
}
