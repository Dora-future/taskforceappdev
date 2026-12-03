# Task Force App

Task Force is a Flutter task planner with a FastAPI backend and PostgreSQL persistence. The Flutter project is at this repository root; the static HTML pages are retained as a separate prototype.

## Project layout

- `lib/`, `android/`, `ios/`, `web/`, `windows/`, `macos/`, and `linux/`: the Flutter client.
- `backend/`: FastAPI account, task, event, mood, planner, and voice transcript API.
- `docs/`: implementation notes and feature documentation.
- `home-page.html` and related HTML files: the earlier browser prototype.

## Run the Flutter client

From the repository root:

```powershell
flutter pub get
flutter run
```

The client uses `http://127.0.0.1:8000` by default on desktop/web and `http://10.0.2.2:8000` on an Android emulator. Set `--dart-define=TASK_FORCE_API_URL=http://<computer-ip>:8000` for a physical device or a different API host.

## Run the backend with PostgreSQL

Use Python 3.11 or newer. Create a virtual environment and install the backend requirements:

```powershell
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

After creating the fresh Neon project, initialize/deploy its configuration from the repository root. Keep the generated `.env.local` private; it is ignored by Git. From the repository root, start the API with:

```powershell
.\start-local.ps1
```

The local launcher reads `DATABASE_URL` and `DATABASE_URL_UNPOOLED` from the root `.env.local` without printing their values, starts the API, and opens the earlier HTML prototype. To run only the API, enter `backend` and run `uvicorn app:app --reload --port 8000` after setting those two environment variables in that terminal.

The API stores account tasks, events, mood check-ins, and voice transcripts in PostgreSQL. Voice audio remains on the device; dictation transcripts are analyzed for explicit dates, times, tasks, events, and reminder times. The planner checks today's scheduled tasks and a mood check-in from the last 24 hours. Without a configured model provider key, planner suggestions use the local fallback.

## Security notes

This is a development prototype. Before production use, add database migrations, HTTPS, token revocation and recovery, request limits, backups, and data retention controls. Never commit `.env.local`, database URLs, or provider keys. See [SECURITY.md](SECURITY.md) and [backend/README.md](backend/README.md).
