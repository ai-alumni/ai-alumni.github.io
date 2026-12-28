import { useEffect, useRef } from 'react'
import { useBlocker } from 'react-router-dom'

const ask = () => window.confirm('저장하지 않은 내용이 사라져요. 이 화면에서 나갈까요?')

/** 저장하지 않은 내용이 있는 화면이 열려 있는지 */
let unsaved: () => boolean = () => false

// 알림을 누르거나 주소를 직접 바꾸면 useBlocker 가 막지 못해요(방문 기록에 라우터가 적는 idx 가 없어요).
// 라우터보다 먼저 받아야 해서, App 이 라우터를 만들기 전에 이 파일을 불러올 때 등록해요.
window.addEventListener('popstate', (e) => {
  if (typeof e.state?.idx === 'number' || !unsaved() || ask()) return
  e.stopImmediatePropagation()
  setTimeout(() => window.history.back())   // 주소가 다 바뀐 다음에 되돌려요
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
    unsaved = () => !released.current
    const unload = (e: BeforeUnloadEvent) => { if (!released.current) e.preventDefault() }
    window.addEventListener('beforeunload', unload)
    return () => { unsaved = () => false; window.removeEventListener('beforeunload', unload) }
  }, [dirty])

  return () => { released.current = true }
}
