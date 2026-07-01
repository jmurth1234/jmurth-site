'use client'
import Link from 'next/link'
import posthog from 'posthog-js'
import { MouseEvent, ReactNode } from 'react'

interface Props {
  href: string
  className?: string
  children: ReactNode
  eventName: string
  eventProperties?: Record<string, unknown>
  external?: boolean
}

export default function TrackedLink({
  href,
  className,
  children,
  eventName,
  eventProperties,
  external,
}: Props) {
  const handleClick = (_e: MouseEvent<HTMLAnchorElement>) => {
    posthog.capture(eventName, eventProperties)
  }

  if (external) {
    return (
      <a
        href={href}
        className={className}
        onClick={handleClick}
        target="_blank"
        rel="noopener noreferrer"
      >
        {children}
      </a>
    )
  }

  return (
    <Link href={href} className={className} onClick={handleClick}>
      {children}
    </Link>
  )
}
