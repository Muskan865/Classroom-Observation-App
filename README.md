# Classroom Observation App

A mobile app that schools use to run classroom observations from start to finish:
a coordinator assigns an observer to a teacher's class, the observer writes up the
lesson, and the teacher reads the feedback, replies and acknowledges it.

Built with **Flutter** (Android, iOS, web) on a **Node.js + TypeScript** REST API
with **PostgreSQL**.

<!-- Demo video: drag the .mp4 into this file in GitHub's web editor and it becomes a link here. -->

## Screenshots

| Coordinator | Observer | Teacher |
| :---: | :---: | :---: |
| <img src="screenshots/coordinator-dashboard.jpg" width="250" alt="Coordinator dashboard"> | <img src="screenshots/observer-dashboard.jpg" width="250" alt="Observer dashboard"> | <img src="screenshots/teacher-dashboard.jpg" width="250" alt="Teacher dashboard"> |
| <img src="screenshots/coordinator-assign.jpg" width="250" alt="Assigning an observation"> | <img src="screenshots/observer-form.jpg" width="250" alt="Observation form"> | <img src="screenshots/teacher-feedback.jpg" width="250" alt="Feedback and comments"> |

## Features

**Coordinator**
- An organisation-wide dashboard with per-campus totals for teachers, observers and completed and pending observations
- Assign, reassign and cancel observations (an observer, a teacher's class and a due date)
- Search and filter every observation by teacher, grade, subject, campus and status
- User management: create, edit, deactivate and remove staff

**Observer**
- A dashboard of assigned and upcoming observations
- Write an observation (strengths, areas for improvement, action items and a summary), save it as a draft and submit it
- The history of each class's past observations

**Teacher**
- See only the feedback that has been submitted about them
- Reply in a comment thread and acknowledge the review

**For every role**
- In-app notifications when an observation is assigned, submitted, commented on or acknowledged
- Profile and password management

## Technical highlights

- **Role-based access on the server.** Each request reloads the user, so a deactivated account or a role change takes effect immediately rather than when the JWT expires. Teachers can only reach their own observations. Another teacher's observation returns `404` instead of `403`, so the API can't be used to check whether an id exists.
- **Observation history is never lost.** Deleting a user who is referenced anywhere deactivates the account instead, backed by `ON DELETE RESTRICT` foreign keys.
- **Copes with a free host's cold start.** The API runs on Render's free tier, which sleeps when idle. The app wakes the server at launch, retries reads with backoff, holds writes until the server answers so nothing is sent twice, and shows a "server is starting" banner rather than an error.
- **Consistent API.** Every response uses one `{ success, data?, message? }` envelope, and the backend is split into routes, controllers and services.
- **CI build.** A GitHub Actions workflow builds a release APK on every push to `frontend/`.

## Tech stack

| Layer | Tools |
| --- | --- |
| Mobile app | Flutter 3.41, Dart, `http`, `shared_preferences` |
| API | Node.js, TypeScript, Express 5, JWT, bcrypt |
| Database | PostgreSQL ([Neon](https://neon.com)), Drizzle ORM and drizzle-kit |
| Hosting | [Render](https://render.com) (API) |
| CI | GitHub Actions (APK build) |

```
Flutter app  ──HTTPS/JSON──▶  Express API (Render)  ──SQL──▶  PostgreSQL (Neon)
```

## Try it

- **Android:** open the [Actions tab](../../actions/workflows/build-apk.yml), choose the latest green run, and download `classroom-observation-apk` from **Artifacts**. Unzip it and install `app-release.apk`; Android will ask you to allow installs from unknown sources.
- **API health check:** <https://classroom-observation-app.onrender.com/health>. The first request after a quiet period can take up to a minute while the free server wakes.

## Run it locally

You need Node.js 20 or later, a PostgreSQL database (local, Docker or a free Neon project) and Flutter 3.41.6.

**1. Start the API**

```bash
cd backend
npm install
```

Create `backend/.env`:

```env
DATABASE_URL=postgres://user:password@host:5432/dbname
JWT_SECRET=any-long-random-string
JWT_EXPIRY=7d
PORT=3000
SEED_PASSWORD=choose-a-demo-password
```

Then create the tables, load the demo data and start the server:

```bash
npm run migrate:push
npm run seed
npm run build && npm start
```

**2. Start the app**

```bash
cd frontend
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api   # Android emulator
flutter run --dart-define-from-file=env/prod.json               # against the hosted API
```

On an Android emulator, `10.0.2.2` reaches your computer. On a real phone, use your computer's LAN IP address instead.

**Demo accounts** (all use your `SEED_PASSWORD`):

| Role | Email |
| --- | --- |
| Coordinator | `coordinator@example.com` |
| Observer | `tariq.hassan@example.com`, `sana.rauf@example.com` |
| Teacher | `ayesha.noor@example.com`, `zainab.malik@example.com` and others |

## Project structure

```
.
├── backend/            Express + TypeScript API
│   └── src/
│       ├── routes/       one router per feature
│       ├── controllers/  request and response handling
│       ├── services/     business logic and queries
│       ├── db/schema/    Drizzle table definitions
│       └── scripts/      seed and reset scripts
├── frontend/           Flutter app
│   └── lib/
│       ├── screens/      one file per screen
│       ├── services/     API client, auth, cold-start retry
│       └── models/
└── .github/workflows/  APK build
```

The full API reference is in [`backend/README.md`](backend/README.md).

## About

This is a portfolio copy of an app I built for a school client. Names, branding and
data have been replaced, and every account and record here is fictional.
