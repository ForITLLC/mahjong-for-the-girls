# Mahjong for the Girls

Design on 30 December 2026, from `main` at `50f5d0c1`. ForIT Apps owns
the site (item 10586, 24 December). Use this page for the current design.
The [original README](README.md) describes the earlier launch site.

## 1. Who uses it

Women looking for a mahjong game in Seattle can find a night, reply to
an invitation or ask about another date. Beginners can read the guide.
The [home page](app/page.tsx), [guide and posters](app/learn/page.tsx),
[card](app/card/page.tsx) and [invitation](app/invite/page.tsx) are public.
The host and approved helpers have a separate events and contacts area.

**The writing pause stays in place.** Treat it as an operating instruction
for this work. The application still contains write handlers. Reviewing
or building the site requires no changes to events, contacts or staff.

## 2. Where the work happens

| Part | Where it runs | What it does |
|---|---|---|
| [Next.js 14](next.config.js) and React 18 | Build server | Exports static pages to `out/`, including seasonal and individual event posters. [The layout](app/layout.tsx) uses Google Fonts at build time. |
| Azure Static Web Apps | Web host | Serves the files, handles Microsoft sign-in and routes API calls to managed Azure Functions. |
| [Public calendar](app/components/Events.tsx) | Browser | Fetches `/api/calendar` when the component mounts. If the request fails or the events field is missing or not an array, computes the recurring dates locally. |
| [Calendar, events and contacts](api/src/functions) | Node 22 Functions | Resolve the schedule, serve public data and handle the administration API. |
| [Data layer](api/src/db.js) | Functions worker | Pools SQL connections when configured. The design calls for a dedicated Azure SQL database on a shared server. |

### Which dates appear

The [calendar](api/src/calendar.js) chooses **one** source for the list.
It compares dates with today in Seattle and sorts upcoming events by date.

1. Use visible SQL events from today onward if there are any. An absent
   connection or a failed read lets the next source take over.
2. Otherwise try [Partiful](api/src/partiful.js). If it returns any records,
   use those dated today or later. An entirely past list gives an empty
   calendar. The browser accepts an empty list.
3. With no Partiful records, compute four upcoming dates for each of two
   fortnightly [sessions](api/src/cadence.js), Thursday and Saturday.

The response allows 15 minutes of caching. Each worker caches the Partiful
result for three hours, or ten minutes if configured links yielded nothing.
[The source list](api/partiful-sources.txt) contains only comments at this
revision. The separate public `GET /api/events` lists visible SQL rows,
including past ones, and returns an empty list if SQL is unavailable.

**Posters follow the build.** [Prebuild](scripts/scrape-partiful.mjs)
tries to read the same Partiful links. The build can continue if it fails.
[Event pages](app/data/events.ts) use the generated Partiful IDs, including
past ones, or a fixed series of recurring dates if that list is empty.
Rebuilding leaves the start dates in `SLOTS` unchanged. Check `POSTER_STEPS`
before relying on a poster link for a later date. SQL events do not
generate static pages, so a calendar link may lack a matching poster.
[Seasonal posters](app/data/posters.ts) have their own IDs and artwork.

## 3. Replies, data and what must survive

- [RSVP buttons](app/components/RsvpButton.tsx) open Partiful when the
  event supplies its RSVP link. Sold-out events disable replies.
- For other available nights the [RSVP dialog](app/components/Rsvp.tsx)
  collects a name, email, response and, where relevant, party size.
  It attempts `POST /api/capture` and separately fills the contact form.
  The dialog does not wait for storage or reserve capacity.
- [Express interest](app/components/ExpressInterest.tsx) replaces only the
  message in the [contact form](app/components/Contact.tsx) with suggested
  text. The name and email stay as entered. Submission requests a draft
  via `mailto:`. This needs a valid recipient and a working mail handler.
  The visitor must send the message. The form itself makes no capture request.

The [SQL migration](db/migrations/001_init.sql) defines three tables.

| Keep | Who uses it and why |
|---|---|
| `dbo.events` | Visitors see visible event details. Administrators also see hidden events. Preserve IDs, dates, visibility, venue and status. |
| `dbo.contacts` | Administrators see contact details, notes, status and source. Capture matches by lowercased email and appends reply notes to an existing contact. |
| `dbo.staff` | The API consults active staff records for administration rights. Preserve membership separately from site files. |

The [contacts handler](api/src/functions/contacts.js) can acknowledge a
request without storing it if SQL is unavailable. Contact notes and
edited events cannot be rebuilt from Git. The admin delete handlers
remove rows. Preserve the repository's [art and QR images](public/img),
poster IDs, schedule rules and source list as well.

## 4. Sign-in, rights and settings

[Static Web Apps](staticwebapp.config.json) requires sign-in for the
admin area and `/api/admin/*`. The [admin page](app/admin/AdminApp.tsx)
reads `/.auth/me` and checks the events API. For configured SQL, the
admin handlers accept an email or domain on the allowlist or an active
staff match. The same rule applies to events and contacts. The code
supports listing, saving and deleting both. Without SQL configuration
the admin handlers return 503.

| Name | Purpose |
|---|---|
| `SQL_CONNECTION_STRING` | Connects the Functions to SQL. The design calls for managed identity (`1f10d21`). |
| `AUTHOR_EMAIL_ALLOWLIST` | Supplies the admin address and domain list. The data layer also defines a default list. |
| [Site settings](app/site.config.ts) | `contactEmailB64` supplies the mail recipient, `instagram` and `instagramHandle` the social link and label, and `gaMeasurementId` the Google Analytics destination. |
| `hidden`, `status`, `rsvpUrl`, `current` | Event visibility, reply availability, external reply destination and the featured seasonal poster, respectively. |
| `ISSUER`, `SUBJECT`, `TENANT`, `CLIENT`, `SITE`, `HOSTS`, `CHECKS` | Production workflow identity, deployment target, hosts and expected responses. |

## 5. Checks, release and recovery

**Merging even a documentation change starts publication.**

- [Check site](.forgejo/workflows/swa-check.yml) runs on pull requests
  to `main`. The [build script](.forgejo/build-site.sh) checks the commit
  and Node version, installs locked packages, builds the export, checks
  the home file and routing configuration, installs production API
  dependencies and checks JavaScript syntax. It has no database or
  browser tests.
- [Publish site](.forgejo/workflows/swa-production.yml) starts on a push
  to `main` or a fresh manual run on that branch. It builds again,
  packages the site and API with a commit and run in `/release.json`,
  and retains the artifact for 14 days. The publish job verifies the
  package and checks that the commit still heads protected `main` twice
  before uploading. No migration runs.
- The last job requires HTTP 200 for each check. It first checks
  that the JSON marker on all three hosts matches the expected commit
  and run. On each host it then looks for the home title at `/` and the
  literal text `"events"` at `/api/calendar`. This does not establish
  that the calendar is valid, contains dates or uses a particular source.
  Forgejo run 51099 passed for `50f5d0c1` on 29 December 2026.

**Recovery.** A failed final check can follow a successful upload. Hold
other releases and compare the run, deployment history and markers on
all three hosts. If only the transfer failed, resolve it before
starting a fresh run on current `main`. The workflow rejects reruns.
To undo a faulty change, restore the affected
files through a reviewed pull request. Merging rebuilds and publishes
a new commit. Check the new markers, home page, calendar and affected
behavior. There is no old-package restore step. Site recovery leaves
SQL data and settings alone.

## 6. Decisions and open work

| Date and source | Decision | Reason |
|---|---|---|
| 2026-06-27 · `1f10d21` | Use a dedicated SQL database on the shared server. | Keep this site's records separate while sharing infrastructure. |
| 2026-10-10 · `c086ade` | Resolve dates on request using Seattle time. | The calendar advances without a scheduled rebuild. |
| 2026-12-29 · `8fb6eec` | Publish only the current protected branch head. | An older queued run must not replace a newer version. |
| 2026-12-30 · item 10914 instructions | Maintain the writing pause. | This documentation review must leave site content and stored records unchanged. |

**Open.** Item 10586 records the question of a preferred host, robots
file and sitemap. The current source contains no robots file or sitemap.

**Not proven.** Current settings, the actual SQL server, database and
authentication method, stored records, backups, a tested restore, delivery
of any reply and the decision to resume writing remain unverified.
