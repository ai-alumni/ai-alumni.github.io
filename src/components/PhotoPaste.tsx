import { useEffect, useRef, useState } from 'react'
import { canReadClipboard, pastedPhotos, readClipboardPhotos } from '../lib/clipboard'
import { detectPlatform } from '../lib/platform'

/**
 * 복사한 사진 붙여넣기. 이 버튼이 있는 화면에서는 Cmd+V·Ctrl+V 도 받아요.
 * 클립보드를 읽지 못하는 브라우저에서는 버튼만 숨겨요. 한 화면에 하나만 둬요.
 */
export function PhotoPaste({ onPaste, disabled = false, className, label = '사진 붙여넣기' }: {
  onPaste: (photos: File[]) => void; disabled?: boolean; className: string; label?: string
}) {
  const [error, setError] = useState('')
  const [{ os }] = useState(() => detectPlatform())
  const latest = useRef({ onPaste, disabled })
  useEffect(() => { latest.current = { onPaste, disabled } })

  const take = (photos: File[]) => {
    if (latest.current.disabled) return
    setError('')
    latest.current.onPaste(photos)
  }

  useEffect(() => {
    // 본문 편집기가 글자로 바꿔 넣기 전에 먼저 받아요 (capture).
    const h = (e: ClipboardEvent) => {
      const photos = pastedPhotos(e)
      if (!photos.length) return
      e.preventDefault()
      e.stopPropagation()
      take(photos)
    }
    document.addEventListener('paste', h, true)
    return () => document.removeEventListener('paste', h, true)
  }, [])

  const key = os === 'mac' ? '⌘V' : os === 'other' ? 'Ctrl+V' : null
  return (
    <>
      {canReadClipboard() && (
        <button type="button" disabled={disabled} className={className}
          onClick={() => { setError(''); readClipboardPhotos().then(take, (e: Error) => setError(e.message)) }}>{label}</button>
      )}
      {key && <span className="basis-full text-xs text-muted">복사한 사진은 {key}로도 넣을 수 있어요.</span>}
      {error && <span role="alert" className="basis-full text-sm text-red-700">{error}</span>}
    </>
  )
}
