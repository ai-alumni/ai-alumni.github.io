import { useEffect, useRef } from 'react'
import { useBlocker } from 'react-router-dom'

/** 저장하지 않은 내용이 있을 때 다른 화면으로 가거나 창을 닫으면 먼저 물어봐요.
 * 저장이 끝나 화면을 옮기기 직전에는 돌려받은 함수를 불러 묻지 않게 해요. */
export function useUnsaved(dirty: boolean) {
  const released = useRef(false)
  const blocker = useBlocker(({ currentLocation, nextLocation }) =>
    dirty && !released.current && currentLocation.pathname !== nextLocation.pathname)

  useEffect(() => {
    if (blocker.state !== 'blocked') return
    if (window.confirm('저장하지 않은 내용이 사라져요. 이 화면에서 나갈까요?')) blocker.proceed()
    else blocker.reset()
  }, [blocker])

  useEffect(() => {
    if (!dirty) return
    const ask = (e: BeforeUnloadEvent) => { if (!released.current) e.preventDefault() }
    window.addEventListener('beforeunload', ask)
    return () => window.removeEventListener('beforeunload', ask)
  }, [dirty])

  return () => { released.current = true }
}
