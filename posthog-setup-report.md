# PostHog post-wizard report

The wizard has completed a deep integration of PostHog analytics into the portfolio site. PostHog is now initialized via `instrumentation-client.ts` using the Next.js 15.3+ recommended approach, with a reverse proxy configured in `next.config.mjs` to route tracking requests through `/ingest`. Ten events are instrumented across six files, covering homepage engagement, content discovery, project interest signals, form interactions, and navigation patterns.

## Events instrumented

| Event name | Description | File |
|---|---|---|
| `hero_cta_clicked` | User clicks a CTA button in the homepage hero section | `src/components/HomepageSections/index.tsx` |
| `contact_cta_clicked` | User clicks a link in the homepage contact CTA section | `src/components/HomepageSections/index.tsx` |
| `see_all_projects_clicked` | User clicks the "See All Projects" link from the featured projects section | `src/components/HomepageSections/index.tsx` |
| `read_more_posts_clicked` | User clicks the "Read More Posts" link from the latest posts section | `src/components/HomepageSections/index.tsx` |
| `project_external_link_clicked` | User clicks a Source Code or Project Site external link on a project card or detail page | `src/components/ProjectSummary/index.tsx` |
| `project_viewed` | User visits a project detail page (top of project engagement funnel) | `src/app/(app)/projects/[slug]/page.tsx` |
| `post_viewed` | User visits a blog post page (top of content engagement funnel) | `src/app/(app)/[year]/[month]/[slug]/page.tsx` |
| `post_pagination_clicked` | User navigates to an older or newer page of the posts listing | `src/app/(app)/posts/page.tsx` |
| `form_submitted` | User successfully submits a Payload CMS form | `src/components/Form/index.tsx` |
| `form_submission_error` | A form submission fails and an error is shown | `src/components/Form/index.tsx` |

### New files created

- `instrumentation-client.ts` — PostHog client-side initialization (Next.js 15.3+ pattern)
- `src/components/TrackedLink/index.tsx` — Client component wrapper for tracked internal/external links
- `src/components/TrackPageView/index.tsx` — Client component that fires a PostHog event on page mount

### Files modified

- `next.config.mjs` — Added `/ingest` reverse proxy rewrites + `skipTrailingSlashRedirect`
- `src/components/HomepageSections/index.tsx` — Replaced CTA links with `TrackedLink`
- `src/components/ProjectSummary/index.tsx` — Added `'use client'` + tracking on external links
- `src/components/Form/index.tsx` — Added `form_submitted` and `form_submission_error` capture + `captureException`
- `src/app/(app)/projects/[slug]/page.tsx` — Added `TrackPageView` for `project_viewed`
- `src/app/(app)/[year]/[month]/[slug]/page.tsx` — Added `TrackPageView` for `post_viewed`
- `src/app/(app)/posts/page.tsx` — Replaced pagination `Link` with `TrackedLink`

## Next steps

We've built a dashboard and five insights to keep an eye on user behaviour across the portfolio:

- **Dashboard**: [Analytics basics (wizard)](https://eu.posthog.com/project/213939/dashboard/787345)
- **Homepage CTA engagement**: [pKrCNZP8](https://eu.posthog.com/project/213939/insights/pKrCNZP8) — hero and contact CTA click trends
- **Content page engagement**: [2otNwrEQ](https://eu.posthog.com/project/213939/insights/2otNwrEQ) — project and post page views over time
- **Project external link clicks**: [iqSQhLam](https://eu.posthog.com/project/213939/insights/iqSQhLam) — which projects attract source/site clicks (breakdown by project title)
- **Form submissions**: [shvHgCU4](https://eu.posthog.com/project/213939/insights/shvHgCU4) — successful submissions vs errors
- **Portfolio navigation clicks**: [zXCJurd6](https://eu.posthog.com/project/213939/insights/zXCJurd6) — "See All Projects", "Read More Posts", and pagination clicks

## Verify before merging

- [ ] Run a full production build (`pnpm build`) and fix any lint or type errors introduced by the generated code.
- [ ] Run the test suite — call sites that were rewritten or instrumented may need updated mocks or fixtures.
- [ ] Add `NEXT_PUBLIC_POSTHOG_PROJECT_TOKEN` and `NEXT_PUBLIC_POSTHOG_HOST` to `.env.example` and any deployment/bootstrap scripts so collaborators know what to set.
- [ ] Wire source-map upload (`posthog-cli sourcemap` or your bundler's upload step) into CI so production stack traces de-minify in PostHog Error Tracking.

### Agent skill

We've left an agent skill folder in your project at `.claude/skills/integration-nextjs-app-router/`. You can use this context for further agent development when using Claude Code. This will help ensure the model provides the most up-to-date approaches for integrating PostHog.
