import { useEffect, useLayoutEffect, useRef } from 'react'
import { useLocation, useNavigationType } from 'react-router-dom'

/** 화면마다 마지막으로 보던 높이. 새로 고침하면 지워져요. */
const seen = new Map<string, number>()
const GIVE_UP = 5000
const SETTLE = 1500

/** 다른 화면으로 가면 맨 위부터, 뒤로·앞으로 가면 보던 자리부터 보여요.
 * 목록은 서버에서 다시 읽어 와서, 화면이 그 높이만큼 길어질 때까지 기다렸다가 옮겨요.
 * 옮긴 뒤에도 위쪽 내용이 늦게 나타나 밀릴 수 있어서 잠깐 더 자리를 지켜요. */
export function ScrollToTop() {
  const { key, pathname } = useLocation()
  const type = useNavigationType()
  const current = useRef({ key, pathname })
  const restoring = useRef(false)

  useEffect(() => {
    window.history.scrollRestoration = 'manual'
    const save = () => { if (!restoring.current) seen.set(current.current.key, window.scrollY) }
    window.addEventListener('scroll', save, { passive: true })
    return () => window.removeEventListener('scroll', save)
  }, [])

  useLayoutEffect(() => {
    const moved = current.current.pathname !== pathname
    current.current = { key, pathname }
    const target = seen.get(key)
    if (type !== 'POP' || target === undefined) {
      if (moved) window.scrollTo(0, 0)   // 같은 화면에서 검색 조건만 바뀔 때는 움직이지 않아요
      seen.set(key, window.scrollY)
      return
    }
    restoring.current = true
    const inputs = ['wheel', 'touchstart', 'pointerdown', 'keydown'] as const
    let settling = false
    const move = () => {
      window.scrollTo(0, target)
      if (settling || Math.abs(window.scrollY - target) >= 2) return
      settling = true
      window.clearTimeout(timer)
      timer = window.setTimeout(stop, SETTLE)
    }
    const watch = new ResizeObserver(move)
    const stop = () => {
      restoring.current = false
      watch.disconnect()
      window.clearTimeout(timer)
      inputs.forEach((n) => window.removeEventListener(n, stop))
    }
    let timer = window.setTimeout(stop, GIVE_UP)
    inputs.forEach((n) => window.addEventListener(n, stop, { passive: true }))   // 직접 움직이기 시작하면 그만둬요
    watch.observe(document.body)
    move()
    return stop
  }, [key, pathname, type])
  return null
}
