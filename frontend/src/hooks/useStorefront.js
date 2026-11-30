import { useEffect, useState } from 'react'

import { storeService } from '../services/storeService'
import { useApi } from './useApi'

const STORAGE_SYNC_KEY = 'jbh-storefront-version'

let storefrontPromise = null
let storefrontVersion = 0
const listeners = new Set()

function notifyListeners() {
  for (const listener of listeners) {
    listener(storefrontVersion)
  }
}

/**
 * Drop cached storefront config/reels so mounted storefront views and open
 * tabs refetch fresh data immediately after Owner Studio updates.
 */
export function clearStorefrontCache(broadcast = true) {
  storefrontPromise = null
  storefrontVersion += 1
  notifyListeners()
  if (broadcast && typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(STORAGE_SYNC_KEY, String(Date.now()))
    } catch {
      /* ignore storage errors in restricted contexts */
    }
  }
}

export function useStorefront() {
  const [version, setVersion] = useState(storefrontVersion)

  useEffect(() => {
    listeners.add(setVersion)
    const onStorage = (event) => {
      if (event.key === STORAGE_SYNC_KEY) {
        clearStorefrontCache(false)
      }
    }
    if (typeof window !== 'undefined') {
      window.addEventListener('storage', onStorage)
    }
    return () => {
      listeners.delete(setVersion)
      if (typeof window !== 'undefined') {
        window.removeEventListener('storage', onStorage)
      }
    }
  }, [])

  const { data, isLoading, error, reload } = useApi(() => {
    storefrontPromise ??= storeService.getStorefront().catch((err) => {
      storefrontPromise = null
      throw err
    })
    return storefrontPromise
  }, [version])

  const refetch = () => {
    clearStorefrontCache(false)
    return reload()
  }

  return {
    data,
    config: data?.config,
    reels: data?.reels,
    isLoading,
    error,
    reload: refetch,
  }
}
