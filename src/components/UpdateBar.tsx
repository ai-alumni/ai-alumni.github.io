import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { watchUpdates } from '../lib/update'
import { Button } from './ui'

/** 새 버전 알림. 글을 쓰는 중이라 저절로 새로 열지 못할 때만 보여요. */
export function UpdateBar() {
  const [ready, setReady] = useState(false)
  const bar = useRef<HTMLDivElement>(null)
  useEffect(() => watchUpdates(() => setReady(true)), [])
  // 띠의 높이를 --update-bar 에 적어, 머리글과 저장 버튼 줄이 띠에 가리지 않고 그 아래에 붙게 해요.
  useLayoutEffect(() => {
    const el = bar.current
    if (!el) return
    const root = document.documentElement
    const watch = new ResizeObserver(() => root.style.setProperty('--update-bar', `${el.offsetHeight}px`))
    watch.observe(el)
    return () => { watch.disconnect(); root.style.removeProperty('--update-bar') }
  }, [ready])
  if (!ready) return null
  return (
    <div ref={bar} role="status" className="sticky top-0 z-40 bg-night text-white flex items-center justify-between md:justify-center gap-4 px-4 py-2 text-[15px]">
      <span>새 버전이 나왔어요. 적던 내용이 있으면 먼저 저장해 주세요.</span>
      <Button variant="light" size="sm" className="shrink-0" onClick={() => window.location.reload()}>새로 고침</Button>
    </div>
  )
}
