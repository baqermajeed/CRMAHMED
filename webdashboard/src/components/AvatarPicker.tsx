import { useEffect, useId, useRef, useState } from 'react'
import { IconCamera } from './icons'
import { Avatar } from './ui'

interface AvatarPickerProps {
  name: string
  currentUrl?: string | null
  file: File | null
  clear: boolean
  onFile: (file: File | null) => void
  onClear: (clear: boolean) => void
}

export function AvatarPicker({
  name,
  currentUrl,
  file,
  clear,
  onFile,
  onClear,
}: AvatarPickerProps) {
  const inputId = useId()
  const inputRef = useRef<HTMLInputElement>(null)
  const [preview, setPreview] = useState<string | null>(null)

  useEffect(() => {
    if (!file) {
      setPreview(null)
      return
    }
    const url = URL.createObjectURL(file)
    setPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [file])

  const shownUrl = clear ? null : preview ?? currentUrl ?? null

  return (
    <div className="avatar-picker">
      <button
        type="button"
        className="avatar-picker-btn"
        onClick={() => inputRef.current?.click()}
        aria-label="اختيار صورة"
      >
        <Avatar name={name || 'موظف'} url={shownUrl} size={84} />
        <span className="avatar-picker-badge">
          <IconCamera size={14} />
        </span>
      </button>
      <div className="avatar-picker-meta">
        <strong>الصورة الشخصية</strong>
        <p>JPG أو PNG · اضغط لتغيير الصورة</p>
        <div className="avatar-picker-actions">
          <label htmlFor={inputId} className="btn btn--ghost btn--sm">
            اختيار صورة
          </label>
          {(shownUrl || file) && (
            <button
              type="button"
              className="btn btn--danger btn--sm"
              onClick={() => {
                onFile(null)
                onClear(true)
                if (inputRef.current) inputRef.current.value = ''
              }}
            >
              حذف الصورة
            </button>
          )}
        </div>
      </div>
      <input
        id={inputId}
        ref={inputRef}
        type="file"
        accept="image/jpeg,image/png,image/webp,image/gif"
        hidden
        onChange={(e) => {
          const next = e.target.files?.[0] ?? null
          onFile(next)
          if (next) onClear(false)
        }}
      />
    </div>
  )
}
