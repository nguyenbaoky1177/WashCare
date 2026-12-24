import { useCallback, useEffect, useState } from 'react'
import { api, getToken } from './api.js'
import { connect, disconnect } from './realtime.js'

import { Ctx } from './app-context.js'

function useStored(key, initial) {
  const [value, setValue] = useState(() => {
    try {
      return JSON.parse(localStorage.getItem(key)) ?? initial
    } catch {
      return initial
    }
  })
  useEffect(() => {
    localStorage.setItem(key, JSON.stringify(value))
  }, [key, value])
  return [value, setValue]
}

export function AppProvider({ children }) {
  const [user, setUser] = useStored('user', null)
  const [cart, setCart] = useStored('cart', {})
  const [toast, setToast] = useState(null)

  const notify = useCallback((text, type = 'success') => setToast({ text, type, id: Date.now() }), [])
  useEffect(() => {
    if (!toast) return
    const t = setTimeout(() => setToast(null), 5000)
    return () => clearTimeout(t)
  }, [toast])

  const signIn = (session) => {
    localStorage.setItem('token', session.token)
    if (session.refreshToken) localStorage.setItem('refreshToken', session.refreshToken)
    setUser(session.user)
  }
  const signOut = useCallback(() => {
    if (getToken()) api('/auth/logout', { method: 'POST' }).catch(() => {})
    localStorage.removeItem('token')
    localStorage.removeItem('refreshToken')
    setUser(null)
  }, [setUser])

  // Kết nối realtime theo phiên đăng nhập; đổi tài khoản thì kết nối lại bằng token mới.
  const userId = user?.id
  useEffect(() => {
    if (!userId) return
    connect()
    return disconnect
  }, [userId])

  useEffect(() => {
    const expired = () => {
      signOut()
      notify('Phiên đăng nhập đã hết, vui lòng đăng nhập lại.', 'danger')
    }
    window.addEventListener('session-expired', expired)
    if (getToken()) api('/auth/me').then(setUser).catch(() => {})
    else setUser(null)
    return () => window.removeEventListener('session-expired', expired)
  }, [signOut, notify, setUser])

  const setQty = (id, qty) =>
    setCart((c) => {
      const next = { ...c }
      if (qty === null) delete next[id]
      else next[id] = qty
      return next
    })

  return (
    <Ctx.Provider value={{ user, setUser, signIn, signOut, cart, setCart, setQty, notify }}>
      {children}
      {toast && (
        <div className="toast-box" role="status">
          <div className={`toast-card ${toast.type}`} key={toast.id}>
            <span className="icon-tile"><i className={`bi bi-${{ danger: 'exclamation-lg', warning: 'bell-fill' }[toast.type] ?? 'check-lg'}`} aria-hidden="true" /></span>
            <span className="flex-grow-1">{toast.text}</span>
            <button type="button" className="btn-close" aria-label="Đóng" onClick={() => setToast(null)} />
          </div>
        </div>
      )}
    </Ctx.Provider>
  )
}
