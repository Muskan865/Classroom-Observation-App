# Classroom Observation Backend

This is the backend service for the Classroom Observation project.
It is a Node.js + TypeScript API using Express and Drizzle ORM with PostgreSQL.

## Project Structure

- `src/`
  - `app.ts` — Express app: middleware, routes, `/health`, error handler
  - `server.ts` — starts the HTTP server and handles graceful shutdown
  - `config/drizzle.config.ts` — Drizzle migration configuration
  - `db/`
    - `index.ts` — database client (`db.ts` is an unused older copy)
    - `schema/` — Drizzle table definitions and enums
    - `migrations/` — generated SQL migration files
  - `middleware/` — authentication and authorization middleware
  - `routes/` — Express routers, one module per feature (`<feature>.routes.ts`)
  - `controllers/` — request/response handling (`<feature>.controller.ts`)
  - `services/` — business logic and database queries (`<feature>.service.ts`)
  - `types/` — shared TypeScript types
  - `utils/` — helpers such as JWT token utilities

## Requirements

- Node.js 20+
- PostgreSQL (local, Docker or a hosted service such as Neon)
- `npm` package manager

## Setup

1. Install dependencies:

```bash
npm install
```

2. Create a `.env` file in `backend/` with at least:

```env
DATABASE_URL=postgres://user:password@localhost:5432/database_name
JWT_SECRET=your_jwt_secret
JWT_EXPIRY=7d
PORT=3000
SEED_PASSWORD=choose-a-demo-password
```

Only `.env` is loaded. Tools that write `.env.local` (such as `neon init`) need the value copied across.

3. Configure PostgreSQL and make sure the database is reachable.

## Database Migrations

This project uses `drizzle-kit` for migrations.

### Generate a migration

```bash
npm run migrate:generate -- <migration_name>
```

Example:

```bash
npm run migrate:generate -- init
```

### Apply migrations

```bash
npm run migrate:push
```

If `npm run migrate:push` fails because `npx` is blocked by PowerShell execution policy, run the command from Windows CMD or use `npx.cmd`.

## Running the App

```bash
npx tsx src/server.ts        # development, straight from TypeScript
npm run build && npm start  # production: compiles to dist/ and runs it
```

The server listens on `PORT` (default `3000`) and answers `GET /health` with
`{ "status": "ok" }` without touching the database. Render uses that as its health check.

### Deployment

The hosted API runs on Render (free plan, Singapore) with the database on Neon:

- Root directory: `backend`
- Build: `npm ci --include=dev && npm run build`
- Start: `npm start`
- Health check: `/health`
- Environment: `DATABASE_URL`, `JWT_SECRET`, `JWT_EXPIRY`, `NODE_ENV=production`

Free services sleep after 15 idle minutes and take about 30–60 s to wake. The app retries through that.

## API

Every response uses the same envelope: `{ success, data?, message? }`.

### Authentication

Protected routes expect `Authorization: Bearer <token>`. The `authenticate`
middleware verifies the signature and then loads the account, rejecting the
request with `401` when the user has been deleted or deactivated since the
token was issued — otherwise a removed staff member would keep access for the
rest of `JWT_EXPIRY`. The role used by `requireRole` is read from that lookup
rather than from the token, so a role change also takes effect immediately.
The cost is one primary-key lookup per authenticated request.

### Auth — `/api/auth`

| Method | Path | Access | Purpose |
| --- | --- | --- | --- |
| `POST` | `/register` | coordinator | Create a user |
| `POST` | `/login` | public | Email + password → JWT |
| `GET` | `/me` | authenticated | Current user (used on app startup) |
| `POST` | `/logout` | authenticated | Client-side session end |
| `POST` | `/refresh` | authenticated | Issue a fresh token |

### Coordinator dashboard — `/api/dashboard/coordinator`

Coordinator-only. Each role gets its own `dashboard/<role>` route module.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Org-wide stats, per-campus overview, observer assignments |

```jsonc
{
  "success": true,
  "data": {
    // Totals across every branch.
    "stats": { "teachers": 28, "observers": 2, "observations": 5, "pending": 2 },
    "campuses": [
      {
        "id": "uuid",
        "name": "Early Years Campus",
        "gradeRange": "PG – Grade 3",   // null when the campus has no classes
        "teachers": 14,
        "observers": 1,
        "observations": { "total": 5, "completed": 3, "pending": 2 },
        "assignments": [
          {
            "id": "uuid",              // observation task id
            "subject": "Numeracy",
            "gradeLevel": "Grade 1",
            "academicYear": "2025-2026",
            "teacherName": "Tariq Hassan",
            "observerName": "Sana Rauf",
            "dueDate": "2026-09-12",
            "status": "not_started"    // see the status table below
          }
        ]
      }
    ]
  }
}
```

### Teacher dashboard — `/api/dashboard/teacher`

Teacher-only, and scoped to `req.user` throughout — no route here takes a
teacher id, so one teacher can never read another's observations.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Campus, review counts, what is still pending, and the teacher's classes |
| `GET` | `/observations?status=` | Every observation shared with the teacher, newest first |
| `GET` | `/observations/:id` | One observation: the write-up and its comment chain |
| `POST` | `/observations/:id/comments` | Add to the chain |
| `POST` | `/observations/:id/acknowledge` | Mark reviewed, optionally with a response |

`:id` is an `observations.id` — the list is keyed by the observation *task*,
but the write-up and the chain both hang off the observation, so each list
entry carries `observationId` for these three routes.

**Visibility.** A teacher only ever sees observations the observer has already
submitted, so `draft` and `not_started` never appear in either response. That
also makes the counts narrower than the coordinator's: `total` is
`pending + reviewed`, where `pending` means submitted and still waiting on the
teacher, and `reviewed` means they have acknowledged it. Passing anything other
than `submitted` or `acknowledged` as `status` is a `400` — the other two would
only ever return an empty list.

```jsonc
// GET /
{
  "success": true,
  "data": {
    "campusName": "Early Years Campus (PG – Gr 3)",
    "gradeRange": "PG – Grade 3",     // across the campus; null when it has no classes
    "stats": { "total": 2, "pending": 1, "reviewed": 1 },
    // The pending ones themselves, newest first.
    "pendingReview": [
      {
        "id": "uuid",                 // observation task id
        "observationId": "uuid",
        "observerName": "Tariq Hassan",
        "subject": "English",
        "gradeLevel": "Grade 3",
        "academicYear": "2025-2026",
        "observationDate": "2025-10-03",
        "status": "submitted"
      }
    ],
    // One card per class the teacher currently holds, ordered by grade.
    "subjects": [
      {
        "id": "uuid",                 // class_assignments.id
        "subject": "English Literacy",
        "gradeLevel": "Grade 2",
        "academicYear": "2025-2026",
        "observations": 1,
        "lastObservationDate": "2025-09-19"   // null when there are none yet
      }
    ]
  }
}
```

`GET /observations` returns `{ "observations": [...], "total": 1 }`, where each
entry has the same shape as a `pendingReview` row.

**Ownership.** An observation belonging to another teacher is a `404`, not a
`403` — the same answer as one that does not exist, so the routes cannot be
used to probe for ids. A malformed `:id` is a `404` for the same reason.

```jsonc
// GET /observations/:id -> { "observation": { ... } }
{
  // ...every field from a list entry, plus:
  "teacherName": "Nour Al-Amin",
  "campusName": "Early Years Campus (PG – Gr 3)",
  "strengths": "...",              // any of these four may be null when the
  "areasForImprovement": "...",    // observer left the field empty; the app
  "actionItems": "...",            // omits the section rather than showing
  "overallSummary": "...",         // an empty card
  "acknowledgedAt": null,          // ISO timestamp once reviewed
  "comments": [
    {
      "id": "uuid",
      "authorId": "uuid",
      "authorName": "Nour Al-Amin",
      "authorRole": "teacher",     // teacher | supervisor | coordinator
      "createdAt": "2026-06-19T09:30:00.000Z",
      "content": "Thank you for the thorough feedback."
    }
  ]
}
```

`POST /observations/:id/comments` takes `{ "content": "..." }` and returns the
created comment. Empty or whitespace-only content is a `400`, as is anything
over 2000 characters.

`POST /observations/:id/acknowledge` takes an optional
`{ "response": "..." }`. The response and the status change are one
transaction — a saved response on an observation that stayed pending is the
worse half-outcome of the two — and the refreshed observation comes back so
the screen re-renders without a second read. Acknowledging twice is a `409`.

Both writes notify the observer (`comment_added` /
`observation_acknowledged`); acknowledgements also reach coordinators, while
comments do not, so a long back-and-forth cannot flood their feed. Neither
alert is allowed to fail the request that raised it.

### Observer — `/api/dashboard/observer` and `/api/observations`

Observer-only (stored role `supervisor`; "Observer" is the product wording).
This is the write side of an observation. Teachers only ever read theirs through
`/api/dashboard/teacher`.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/api/dashboard/observer` | Assigned and upcoming tasks, counts and recent observations |
| `POST` | `/api/observations` | Start an observation from a task (creates a `draft`) |
| `GET` | `/api/observations/classes` | Classes the observer can observe |
| `GET` | `/api/observations/class/:classAssignmentId` | One class's observation history |
| `GET` | `/api/observations/:id` | One observation |
| `PATCH` | `/api/observations/:id` | Save draft fields |
| `DELETE` | `/api/observations/:id` | Delete an observation (`409` once the teacher has acknowledged it) |
| `POST` | `/api/observations/:id/submit` | Submit: the teacher can now see it and is notified |

### Observation tasks — `/api/observation-tasks`

An observation task is one observer being asked to observe one teacher's class
by a due date. Every route is coordinator-only.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/?search=&branchId=&status=` | The Observations list — every task, newest first |
| `GET` | `/options` | Observers and active teacher/class postings per campus, for the "new assignment" form |
| `POST` | `/` | Create an assignment |
| `PATCH` | `/:id` | Reassign: change the observer or due date |
| `DELETE` | `/:id` | Cancel an assignment |

`GET /` powers the Observations screen. `search` matches the teacher name, the
grade level or the subject (case-insensitive substring; `%` and `_` are matched
literally). `status` is one of:

| Status | Meaning |
| --- | --- |
| `not_started` | The task exists but has no `observations` row yet |
| `draft` | `observations.status = 'draft'` — started, not submitted |
| `submitted` | `observations.status = 'submitted'` |
| `acknowledged` | `observations.status = 'acknowledged'` |

Each row carries a `date`, which is the observation date once one exists and
the task's due date until then; the list is sorted by it, newest first. An
unrecognised `status` is a `400`.

```jsonc
// POST body
{
  "classAssignmentId": "uuid",  // class_assignments.id, from /options
  "observerId": "uuid",
  "dueDate": "2026-10-09"       // YYYY-MM-DD
}
```

Rejections: `400` missing fields or an invalid date, `404` unknown class
assignment or observer, `409` an inactive class assignment, an observer from a
different campus, or a duplicate of an existing assignment (same class,
observer and due date).

### User management — `/api/users`

Coordinator-only. Backs the User Management screen.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/?role=teacher\|supervisor\|coordinator&includeInactive=true` | List staff |
| `POST` | `/` | Create a user |
| `PATCH` | `/:id` | Update any subset of `name, email, phone, password, role, branchId, isActive` |
| `DELETE` | `/:id` | Remove, or deactivate when referenced (see below) |

`GET` returns, per user, the campus name plus the grade levels they currently
teach and an `observationCount` — observations a teacher is subject to, or an
observer is responsible for. Inactive users are hidden unless
`includeInactive=true`.

`DELETE` removes the row only when nothing references the user. If they appear
in any class assignment, observation task or comment, the account is
deactivated instead (`{ "removed": false }`) so observation history is never
orphaned — those foreign keys are `ON DELETE RESTRICT`. Reactivate with
`PATCH { "isActive": true }`. A coordinator cannot delete their own account,
which also guarantees at least one coordinator always remains.

Rejections: `400` missing/invalid fields, a password under 8 characters, or a
teacher/observer with no campus (`chk_branch_required`); `404` unknown user or
campus; `409` an email or phone already in use, or self-deletion.

### Notifications — `/api/notifications`

Any signed-in role. Every route is scoped to the caller's own feed, so a user
can never read or clear someone else's.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | `{ notifications, unreadCount }`, newest first (100 most recent) |
| `PATCH` | `/:id/read` | Mark one read — `404` if it is not the caller's |
| `PATCH` | `/read-all` | Mark every unread one read, returns `{ updated }` |

Types come straight from the `notification_type` enum: `task_assigned`,
`observation_submitted`, `observation_acknowledged`, `comment_added`.

**Who raises them.** The recipient rules live in `src/services/notification.service.ts`:

| Type | Raised by | Recipients |
| --- | --- | --- |
| `task_assigned` | creating or reassigning a task | the observer and every active coordinator |
| `observation_submitted` | an observer submitting | the teacher and coordinators |
| `comment_added` | a teacher commenting | the observer |
| `observation_acknowledged` | a teacher acknowledging | the observer and coordinators |

Writing an alert is best effort. A failure is logged and never fails the
request that raised it.

### Profile — `/api/profile`

Any signed-in role, always acting on the caller's own account.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/` | Name, email, phone, role, campus (`branchName`) and picture |
| `PATCH` | `/` | Update own `name`, `email`, `phone` |
| `PATCH` | `/password` | `{ currentPassword, newPassword }` |

Role and campus are deliberately **not** editable here — those stay with the
coordinator's user management screen, so a teacher cannot promote themselves.
Updates reuse the same validation as `/api/users`, so a duplicate email is a
`409` and a malformed one a `400`. A wrong current password is a `401`; a new
password under 8 characters is a `400`. `branchName` is null for coordinators,
who are not bound to a campus.

### Campuses — `/api/branches`

| Method | Path | Access | Purpose |
| --- | --- | --- | --- |
| `GET` | `/` | authenticated | Id and name of every campus, for pickers |

Counting rules:

- Staff counts include active users only (`users.is_active`).
- An "observation" is an `observation_tasks` row; it is `completed` once its
  observation is `submitted` or `acknowledged`, and `pending` while it is still
  `not_started` or `draft`.
- Per-assignment `status` uses the shared vocabulary defined in
  `src/types/observationStatus.ts` — the same four values the Observations list
  returns, so both screens read the same way.
- Assignments cover currently active teacher postings (`class_assignments.is_active`).

## Environment Variables

- `DATABASE_URL` — PostgreSQL connection string
- `JWT_SECRET` — secret used to sign JWT tokens
- `JWT_EXPIRY` — token lifetime (default: `7d`)
- `PORT` — HTTP port (default: `3000`)
- `NODE_ENV` — `development` includes error messages in 500 responses
- `SEED_PASSWORD` — password given to every seeded account

## Notes

- The database schema is defined in `src/db/schema/` and includes tables for users, branches, classes, assignments, observations, comments, and notifications.
- The current `src/db/migrations/` folder contains generated SQL migration files, but migrations must be regenerated after schema changes.
- If you make schema changes, generate a new migration rather than editing old SQL manually.
- A class is a `(branch, grade level, academic year, subject)` — `uq_classes`
  keys on all four, so one grade can run several subjects side by side.
  `0001_add_class_subject` backfills existing rows with `'General'` through a
  temporary column default, then drops the default so new rows must state
  their own subject.
- `migrate:push` compares the schema against the database and writes its own
  statements — it does **not** run the files in `migrations/`. For
  `0001_add_class_subject` it generated a `NOT NULL` add with no default,
  which fails against any database that already has classes. That migration
  was applied by running its SQL directly instead. Check what `push` intends
  before accepting it on a populated database; when the two disagree, the
  migration file is the one that was written for existing rows.

## Seed Data

Both scripts are idempotent — every insert is keyed on a unique index already
in the schema, so re-running them never duplicates rows. Local/demo only.

```bash
npm run seed                              # the whole org: campuses, staff, classes, observations
npm run seed:observer                     # sample history for tariq.hassan@example.com
npm run seed:teacher                      # sample classes for teacher@example.com
npm run seed:teacher -- someone@x.com     # ...or any other existing teacher
```

`seed:teacher` fills out one teacher's dashboard and covers the cases it has to
get right: a subject observed twice, a subject never observed, one observation
still waiting on the teacher, and a draft that must stay hidden from them. It
requires the teacher to already exist and never touches an account or a
password — create the user first, through `/api/auth/register` or `npm run
seed`.

## Helpful Commands

```bash
npm install
npm run migrate:push        # create or update tables
npm run seed                # demo data
npx tsx src/server.ts       # run
npm run db:reset            # wipes every table. Never point this at production
```
