# FYKMOT Academy — Long-term Mathematics Olympiad Platform

A multi-year platform for Foon Yew Kulai Mathematics Olympiad Team. The project keeps the original React + TypeScript + Supabase game foundation and adds annual camp archives, a reusable resource library, appointed administrator access, camp-linked game rooms, and a deployment / backup runbook.

## Platform modules

- **Public Home** — public landing page and room entry point.
- **Camps** — annual editions (2026, 2027, 2028, …), with draft / published / archived status and optional registration links.
- **Lobby & Live Game** — six-digit room codes, four teams, buzzer flow, host controls, score adjustments.
- **Question Bank** — reusable question records and image attachments.
- **Resources** — published lecture notes, worksheets, solutions, videos and external learning links.
- **Leaderboard** — room team standings.
- **Admin** — appointed administrator access, camp publishing, resource publishing and platform maintenance reminders.

## Stack

- React 18 + TypeScript + Vite
- Supabase Auth, Postgres, Row Level Security, Storage and Realtime
- Vercel (or another static hosting provider) for the frontend

## 1. Local development

Requirements: Node.js 20+ and npm.

```bash
npm install
cp .env.example .env.local
npm run dev
```

Without Supabase environment variables, the site runs in local preview mode. Preview data is not persistent and does not support cross-device play.

## 2. Create and configure Supabase

1. Create a project in the Supabase dashboard.
2. In **Authentication → Providers**, enable **Anonymous Sign-Ins** for student room participation. Keep email sign-in enabled for committee/admin accounts.
3. In **SQL Editor**, run these files in order:
   - `supabase/migrations/0001_init.sql`
   - `supabase/migrations/0002_long_term_platform.sql`
4. In **Project Settings → API**, copy the Project URL and publishable (or anon) key.
5. Put them in `.env.local`:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
```

6. Restart the dev server.

**Never put a Supabase `service_role` / secret key in the browser, `.env.local` variables prefixed with `VITE_`, GitHub, or a public issue.** The browser must use only the publishable / anon key; database access is restricted by RLS and RPC checks.

## 3. Appoint platform administrators

Admin access is intentionally not available through public self-registration.

1. Open the Admin page and send a secure sign-in link to the committee member's email.
2. The member opens the link in the same browser and authenticates.
3. In Supabase **Authentication → Users**, copy the authenticated user's UUID.
4. In SQL Editor, appoint that exact user:

```sql
insert into public.platform_admins(user_id, display_name)
values ('AUTH-USER-UUID', 'FYKMOT Committee');
```

5. Refresh the site. The Admin page should now show the publishing controls.
6. To revoke access:

```sql
delete from public.platform_admins where user_id = 'AUTH-USER-UUID';
```

Only trusted committee accounts should be appointed. Admin membership is stored separately from student room membership.

## 4. Create the annual camp archive

1. Open **Camps** as an appointed administrator.
2. Create a new camp draft and give it a unique year/title.
3. Open **Admin → Camp publishing** and publish it when ready.
4. Hosts can select a published edition when creating a game room. Practice rooms can remain unassigned to a camp.
5. Add lecture notes, worksheets, solutions or video links in **Resources**. New resources start as drafts and must be published from Admin.

The database uses a stable camp UUID, so room and resource relationships do not depend on the year or display title.

## 5. Deploy

1. Push the project to a private or public GitHub repository (do not commit `.env.local`).
2. Import the repository into Vercel.
3. Framework preset: **Vite**; Build command: `npm run build`; Output directory: `dist`.
4. Add `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` to Vercel Environment Variables for Preview and Production.
5. Deploy and test the deployed URL from separate devices / browsers.

A custom domain can be connected later from the hosting provider. Keep the domain registrar account under committee ownership rather than an individual student's personal account.

## 6. Backups and continuity

For a sustainable committee-run platform:

- Use a Supabase plan and backup schedule appropriate to the value and volume of the data. Do not assume a free project is a permanent archival guarantee.
- Export the database regularly and keep a second copy in committee-controlled storage.
- Keep source code in a committee-owned GitHub organization/repository and require at least two maintainers.
- Record who controls the domain, hosting, Supabase project and recovery email in the committee handover document.
- Review `platform_admins` after every committee handover; revoke former administrators promptly.
- Test a restore procedure at least once per year before the next camp.
- Avoid collecting unnecessary student personal data. Use display names for game participation; obtain consent before publishing identifiable photos or results.

## 7. Current implementation status — important

This is an upgraded foundation, not yet a fully certified production competition system. The multi-year camp / resource / admin data model is added, and game rooms can be associated with a published camp. The original real-time buzzer and score controls remain in the project.

Before using it for a high-stakes live event, the following game features still require implementation and end-to-end testing:

- Publish a game session and immutable question snapshots to `game_sessions` / `game_questions`; currently the Question Bank and session builder are not yet a complete cross-device session publisher.
- Server-authoritative countdown, timer recovery and next-question synchronization across all clients.
- Full Jeopardy board/category/point selection and Individual Quiz answer submission, server-side marking, accuracy and streaks.
- Strictly hide correct answers and explanations from student clients until host reveal; review the current question read path before storing confidential contest questions.
- Automated tests for RLS, RPC authorization, room-code collisions, reconnects and concurrent buzz events.
- A separate end-to-end rehearsal with multiple phones and browsers.

Do not use the current UI preview as proof that all multiplayer modes are production-ready. The preview mode is only for visual checks.

## Project structure

```text
src/                         React application and Supabase client
supabase/migrations/          Initial schema + long-term platform migration
.env.example                 Browser-safe environment variable template
```


## Treasure Hunt — The Four Kingdoms

The Academy includes a Host-led, sequential 4-team treasure strategy game.

### Rules in v1

- 9 × 9 grid, 4 kingdoms, 10 rounds.
- Teams start with 100 Gold and receive 5 Action Points (AP) at the beginning of each round.
- Turn order is Red → Blue → Green → Yellow.
- Move to an orthogonally adjacent tile (1 AP; mountains and rivers cost 2 AP).
- Explore the current tile (2 AP); dig a discovered chest (1 AP) and solve its maths challenge.
- Buy a clue (10 Gold + 1 AP), place a trap (30 Gold + 2 AP), or attack an adjacent rival (10 Gold + 2 AP).
- Host controls all actions and answer adjudication. Maths answers support automatic checking or manual Host judgement.
- Student/public status RPC returns only round, team names, Gold and scores. It does not return coordinates, tile terrain, exploration state, traps, treasure positions or answer keys.

### Supabase setup

After applying migrations 0001 and 0002, run:

```text
supabase/migrations/0003_treasure_hunt.sql
```

The migration creates the Treasure Hunt schema and Host-only RPC actions. It does not modify the existing room, buzzer, question bank, camp or resource tables.

### Use

1. Sign in as an authenticated Host (the app's existing anonymous session is sufficient for creating a practice game).
2. Open **Treasure Hunt** from the Academy navigation.
3. Create a game and share its six-digit code.
4. Switch to Student and enter the code to view the public expedition status. Student views do not expose map locations.
5. Host starts the game and advances turns sequentially. The Host map is private.
6. For a live multi-device event, configure Supabase environment variables and apply all three migrations.

### Current scope and rehearsal notes

The first release implements the core map, sequential turns, movement, exploration, treasure challenges, clues, traps, attacks, turn/round progression and public score status. Alliance negotiation, trade, random event cards, custom map editor, hidden missions, and student team-specific private views are planned follow-ups. Run a four-browser rehearsal and review RLS/RPC policies before a high-stakes event. Local preview is single-browser only and is not multiplayer persistence.
