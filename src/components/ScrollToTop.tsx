import { useLayoutEffect } from 'react'
import { useLocation, useNavigationType } from 'react-router-dom'

/** 다른 화면으로 가면 맨 위부터 보여요. 뒤로·앞으로 가기는 건드리지 않고 브라우저에 맡겨요. */
export function ScrollToTop() {
  const { pathname } = useLocation()
  const type = useNavigationType()
  useLayoutEffect(() => {
    if (type !== 'POP') window.scrollTo(0, 0)
    // 같은 화면에서 검색 조건만 바뀔 때는 움직이지 않아요.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pathname])
  return null
}
