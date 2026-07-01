'use client'
import posthog from 'posthog-js'
import { useEffect } from 'react'

interface Props {
  eventName: string
  properties?: Record<string, unknown>
}

export default function TrackPageView({ eventName, properties }: Props) {
  useEffect(() => {
    posthog.capture(eventName, properties)
    // Run only once on mount
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  return null
}
