# Task Force AI and automation: development guide

This guide records what has been implemented, how each part works, and what should be built next. It is written for the current static HTML prototype and the planned Flutter + FastAPI application described in `final_report_text.txt`.

## 1. Current system at a glance

```text
home-page.html (capture task / request breakdown / open voice and event tools)
       │ POST {task, maxSteps}
       ▼
backend/app.py  POST /breakdown ──► configured model provider
       │                                  │
       │◄──── validated steps / fallback ◄─┘
       ▼
editable suggestions ── user confirms ──► visible task list

Settings ──► local preferences (tfSettings)
voice-notes.html ──► microphone recording ──► IndexedDB in this browser
event-planner.html ──► local approval queue ──► notification while page is open / .ics export
Backend POST /decision ──► explainable intent proposal (no execution)
Backend POST /automation/proposals ──► pending proposal only
```

The HTML pages are a prototype, not a deployed multi-user app. `localStorage` is browser-local, reminders only run while the settings page is open, and the automation endpoint does not connect a calendar or execute external actions.

## 2. Voice notes, decision engine, planner, and notifications

### Step 6 — Record and store voice notes

**File:** `voice-notes.html`; opened from the Home screen's **Capture a thought** action.

The page requests microphone permission only after **Start recording** is pressed. `getUserMedia({audio:true})` supplies the audio stream and `MediaRecorder` records it. On stop, a Blob plus title, timestamp, and optional transcript is written to an IndexedDB object store named `notes` in the `taskforce-voice-notes` database. The user can play the recording and delete it. Nothing is uploaded to the backend.

If available, `SpeechRecognition`/`webkitSpeechRecognition` displays a live transcript, which is stored alongside the audio. Speech recognition availability and its data processing are browser-dependent; some browsers may use a remote speech service. The page must clearly explain this before production use. No automatic transcript-to-task action occurs.

### Step 7 — Add a transparent decision-maker endpoint

**File:** `backend/app.py`, `POST /decision`.

The first decision engine uses explicit keyword/rule checks. It returns an intent (`task`, `reminder`, `calendar_event`, `note`, or `unclear`), a confidence estimate, and a short rationale. For task/reminder/event intents it returns a proposal with `awaiting_confirmation`; note and unclear intents return no action proposal. This is deliberately narrow and inspectable, not a multi-agent system and not a validated understanding model. It never writes to a calendar or schedules a reminder.

Example:

```http
POST /decision
Content-Type: application/json

{"text":"Remind me to call the clinic tomorrow"}
```

The response includes `intent`, `confidence`, `rationale`, `requiresConfirmation: true`, and a proposal. A later version should combine a model's structured intent extraction with deterministic policy validation, but user confirmation must remain required.

### Step 8 — Create and approve an event/reminder plan

**File:** `event-planner.html`; opened from Home's **Plan an event** quick action.

The planner accepts a title, local date/time, plan type, and reminder offset. It stores proposed items in browser `localStorage` with `status: "pending"`. The user must click **Approve plan** before it becomes approved locally. Approved calendar events can be exported as `.ics` for import into a calendar application. This is a portable file handoff, not a live calendar connection or two-way sync.

### Step 9 — Browser notifications

The planner asks for notification permission only after the user presses **Enable notifications**. It schedules a browser `Notification` with `setTimeout` for approved plans. This works only while the event-planner page/browser process remains alive, and long browser timers may be suspended. It is not dependable background delivery. Production mobile reminders must use Flutter platform notification APIs (Android/iOS), persisted schedule definitions, timezone-aware recurrence, permission checks, and rescheduling after restart/device changes.

### Step 10 — Integration boundaries

At this stage, audio stays in local IndexedDB, events and approval state stay in localStorage, `.ics` is exported for manual calendar import, and the API decision engine only proposes. A real connected calendar requires backend OAuth, provider token protection, minimal scopes, event CRUD, webhook/sync handling, disconnect and revocation. Real notifications require the native app scheduler or a managed push-notification service. These connections cannot be completed with static HTML alone; they also need provider credentials, authenticated user identity, and a deployed backend.

## 3. What has been implemented, step by step

### Step 1 — Add AI and automation preferences

**File:** `settings-page.html`

The settings page adds an **AI and automations** row. The settings object includes:

```js
const defaults = {
  // Existing accessibility and prototype preferences...
  aiEnabled: true,
  aiEndpoint: '',
  dailyNudge: false
};
```

`aiEnabled` lets the user turn suggestions off. `aiEndpoint` is the base URL of a backend they control; the page appends `/breakdown`. `dailyNudge` is an optional once-per-local-day prompt. These values are saved in `tfSettings` in local browser storage. The endpoint URL is not a secret, but provider credentials must never be stored here.

When enabled, the nudge checks `tfLastNudge` and shows a gentle message while the page is open. This is a prototype timer, not an operating-system notification or background scheduler. A production mobile app should use an OS notification scheduler and persisted reminder records.

### Step 2 — Make task breakdown reviewable

**File:** `home-page.html`

The **Break it down** action accepts a task description. The `suggestSteps(task)` function:

1. Reads the AI preference and exits if AI suggestions are disabled.
2. If an endpoint is configured, sends JSON to `POST {endpoint}/breakdown`.
3. Otherwise creates a small local fallback suggestion set.
4. Returns no more than five non-empty suggestions to the interface.

Example browser request:

```js
fetch(`${endpoint}/breakdown`, {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ task, maxSteps: 5 })
});
```

The app renders the suggestions as editable inputs. It adds only non-empty steps after the user presses **Add selected steps**. This keeps the model advisory: it cannot create tasks, reminders, or calendar events by itself. Task text is inserted with DOM text/value APIs rather than interpreted as HTML.

### Step 3 — Add the FastAPI service

**Files:** `backend/app.py`, `backend/requirements.txt`

`BreakdownRequest` validates the task length and bounds the requested step count. `POST /breakdown` calls `model_steps`; if no key is configured, the provider errors, or the response cannot be parsed, it returns simple local fallback steps. Provider failures do not expose raw provider errors to the browser.

`model_steps` reads `OPENAI_API_KEY`, `OPENAI_MODEL`, and `OPENAI_BASE_URL` from the backend process environment. It sends a narrow prompt asking only for task steps, then validates the JSON shape and clips the count and length. The key stays on the backend. The default model name is a configuration default; choose a currently available model in the deployment environment.

`GET /health` reports whether a key exists, without returning the key. CORS origins are configured with `TASK_FORCE_CORS_ORIGINS`; production must list only the actual app origins.

### Step 4 — Define a confirmation-only automation contract

**File:** `backend/app.py`

`POST /automation/proposals` accepts a limited kind (`reminder`, `calendar_event`, or `task`) and returns an ID, timestamp, and `awaiting_confirmation` status. It only constructs a response. There is no database, user identity, approval endpoint, calendar integration, or execution code yet. This is intentional: external automation must be authenticated, authorized, approved, idempotent, and auditable before it can run.

### Step 5 — Document local setup

**Files:** `backend/README.md`, `backend/.env.example`

The example environment file documents configuration names and contains no credentials. Copy it to a private `.env` only when using a local environment that loads `.env`; the current `app.py` reads process environment variables and does not automatically load `.env`. For a local PowerShell session, configure a key without committing it:

```powershell
$env:OPENAI_API_KEY = 'your-provider-key'
$env:OPENAI_MODEL = 'your-enabled-model'
uvicorn app:app --reload --port 8000
```

## 4. Connect and run the current app locally

The workspace includes `start-local.ps1`, which creates a private backend virtual environment, installs the API packages if needed, starts the API at `127.0.0.1:8000`, serves the prototype at `127.0.0.1:5500`, checks the API health endpoint, and opens the home page. Run it from PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\start-local.ps1 -InstallDependencies
```

The execution-policy change applies only to the current PowerShell process. To use a real model, set the provider key in the same PowerShell session before launching:

```powershell
$env:OPENAI_API_KEY = 'your-provider-key'
$env:OPENAI_MODEL = 'your-enabled-model'
.\start-local.ps1
```

Without a key the app-backend connection still works, but `/breakdown` reports `local-fallback`. The model provider has not been verified until the Settings connection check says `model key configured` and a breakdown request returns `source: model` in the API response.

**Environment status (2 November 2026):** the current workspace exposes `python.exe` as a Windows Store alias, but invoking it fails; no Python runtime or backend dependencies are installed. Therefore the local API and model request could not be started or verified in this environment. Install Python 3.11+ and rerun the command above. The API key must be set in the same shell that launches the script; do not paste it into project files, chat, or browser settings.

### Manual startup

From the workspace root in PowerShell:

```powershell
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn app:app --reload --port 8000
```

Open `http://127.0.0.1:8000/docs` for FastAPI's interactive API documentation. The launcher serves static pages from `http://127.0.0.1:5500`, an allowed CORS origin. In **Settings → AI and automations**, choose **Check connection**. Set the backend URL to `http://127.0.0.1:8000` if not already configured.

Without an API key, `/breakdown` still works using the local fallback. With a valid backend provider key and model setting, it attempts model-generated steps and falls back if the provider is unavailable.

## 5. API contracts and example calls

### Health check

```http
GET /health
```

Example response:

```json
{"status":"ok","ai":"local-fallback"}
```

### Task breakdown

```http
POST /breakdown
Content-Type: application/json

{"task":"Prepare for my appointment","maxSteps":5}
```

Response shape:

```json
{
  "steps": ["Gather what you need for Prepare for my appointment", "Start the first small part of Prepare for my appointment"],
  "source": "local-fallback",
  "message": "The AI service was unavailable, so these simple suggestions were created locally."
}
```

`source` is `model` or `local-fallback`. The browser currently consumes `steps` and may ignore the other fields.

### Automation proposal

```http
POST /automation/proposals
Content-Type: application/json

{"kind":"reminder","title":"Review project notes","details":"Tomorrow morning","startsAt":"2026-11-03T09:00:00Z"}
```

This returns an `awaiting_confirmation` proposal. It does **not** schedule the reminder. A real scheduler should store the proposal under the authenticated user, display the exact action and time, require explicit approval, and record the execution result.

### Decision engine

`POST /decision` accepts `{ "text": "Remind me to call the clinic tomorrow" }`. The response labels the inferred intent, includes confidence and rationale, and returns a proposal only for action-like intents. A proposal always says `requiresConfirmation: true`.

## 6. What is not implemented yet

- Persistent tasks, users, reminders, and automation proposals in a database.
- Authentication, per-user authorization, token/session security, rate limits, and audit persistence.
- A Flutter client; the current UI remains the existing static HTML prototype.
- Calendar provider OAuth, live calendar read/write/sync, reminder delivery, and revocation; current `.ics` export requires manual import.
- Dependable background notification scheduling and recurrence/time-zone handling; current browser notifications require the planner page to remain open.
- Server-side voice upload/transcription; current audio recordings remain local and browser speech recognition support varies.
- Any image/emotion analysis. Emotion detection needs separate research, consent, accuracy/bias review, and a clear non-diagnostic purpose before implementation.
- Model-provider privacy/retention review, budget limits, request monitoring, and production observability.
- Automated Python or browser integration tests. The previous environment did not provide a working Python launcher, so backend runtime behavior has not been verified here.

## 7. Recommended next steps, in order

1. **Stabilise the backend contract:** install Python in the development environment, start the API, and verify the three routes and validation limits. Add tests for fallback, malformed provider responses, timeout, max-step bounds, and proposal status.
2. **Persist user-owned data:** choose a database, add user/task/reminder/proposal schemas and migrations, and add authentication before saving personal task content.
3. **Connect the real Flutter client:** replace local-only task changes with authenticated API calls while retaining editable AI suggestions and accessible confirmation screens.
4. **Build the approval lifecycle:** add `GET`/`POST` approval and cancellation routes, one-time/idempotent proposal execution, an audit event, and undo/revoke behavior where the provider supports it.
5. **Add one integration at a time:** start with local notifications or one calendar provider. Implement OAuth securely on the backend, minimal scopes, explicit connection state, disconnect/revocation, timezone handling, and duplicate prevention.
6. **Add operational controls:** HTTPS, exact CORS origins, secrets manager, rate limits, request-size caps, model budget limits, safe logging, retention/deletion, monitoring, and incident handling.
7. **Evaluate with users:** accessibility checks, task completion, comprehension of AI/automation, refusal and undo scenarios, and reminder burden. Treat any emotion-related feature as a separate evidence and consent decision.

## 8. Verification checklist

- [ ] `GET /health` succeeds with and without a provider key.
- [ ] `/breakdown` rejects too-short/too-long tasks and invalid `maxSteps` values.
- [ ] Provider timeout or malformed JSON returns the local fallback.
- [ ] UI makes suggestions editable and adds only selected non-empty steps.
- [ ] AI disabled means no model endpoint request is sent.
- [ ] Proposal response always requires confirmation and does not execute an action.
- [ ] Voice recording requests permission only after the user starts it; local playback and deletion work.
- [ ] Speech recognition is optional, its browser/provider behavior is explained, and there is no silent task creation.
- [ ] Event plans remain pending until approved; `.ics` export imports into a calendar correctly.
- [ ] Notification permission is user-initiated; foreground-only limits are clear.
- [ ] Browser storage contains no model provider credentials.
- [ ] CORS allows the intended local app origin and rejects unrelated origins.
- [ ] Reminder behavior is clearly understood as foreground-only until native scheduling exists.

## 9. Files involved

- `home-page.html` — task capture, breakdown interaction, editing, and explicit add step.
- `voice-notes.html` — microphone recording, optional speech transcript, IndexedDB storage, playback, and delete.
- `event-planner.html` — event/reminder proposal, confirmation, foreground browser notification, and `.ics` export.
- `settings-page.html` — AI/reminder preferences and backend endpoint configuration.
- `backend/app.py` — FastAPI endpoints, provider call, fallback, transparent decision rule, and pending proposal response.
- `backend/requirements.txt` — Python package requirements.
- `backend/.env.example` — names of backend configuration values; no secrets.
- `backend/README.md` — concise service setup and integration notes.
- `SECURITY.md` — prototype security limits and production security/privacy preparation.
- `final_report_text.txt` — project requirements and target Flutter/FastAPI architecture.

## Task manager screen reference update

The latest user-provided reference supersedes the earlier menu/calendar mockup. `task-management.html` now matches the screenshot of the running Task manager page: full dark-navy canvas, blue top bar with back arrow and title, one wide rounded task field, calendar-date picker icon, rounded Add button, and centered empty-state message. It omits the earlier phone-framed menu and bottom navigation to match this latest reference.

The task entry now works locally. Submitting a non-empty title creates a task row. The optional date control stores and displays a due date. Checkbox changes mark tasks complete, and the delete control removes a task. Items persist under the browser `localStorage` key `tfTaskManagerItems`. This is device-local prototype storage, not account sync.

Implementation sequence: (1) replace the earlier task menu layout with a full-screen task manager shell; (2) recreate the top bar, input/date/Add row, and empty-list placement from the reference; (3) add submit, render, completion, delete, and local-storage handlers; (4) retain the existing Home/Settings Tasks links to this page; (5) run a JavaScript syntax check. The app at `localhost:57596` remains a separate debug server; this page is the matching standalone implementation in this workspace.

## Voice notes empty-state fix

The recorder page appeared empty when a user had not saved a recording because startup called `refresh()`, which cleared the note list and appended nothing for an empty IndexedDB result. `voice-notes.html` now renders a clear empty-state card after that query, alongside a visible recording card and navigation links. If IndexedDB is unavailable, the page now displays a recovery hint. Opening via `file://` also displays the local-server URL because microphone APIs require a secure context such as localhost or HTTPS. The recorder still requests microphone access only when Start recording is pressed.

Verification: the page's script was checked with `node --check`. A real microphone permission and playback check requires opening `http://localhost:5500/voice-notes.html` in a browser and allowing microphone access.

## Settings greeting personalization

The Flutter Settings header previously used `TaskForcePreferences.name` to show `Hi, Morgan` (or a saved profile name). Settings is a shared product screen, so that personal greeting has been removed. The header now starts with the neutral **Settings** title and retains the subtitle “Make Task Force work the way you do.” No profile data or other screen behavior changed.

Code location: `C:\Users\phddo\taskforce_app\lib\screens\settings_screen.dart`, in `_SettingsScreenState._header()`. The two widgets removed were the profile greeting `Text` and its spacer. This prevents a default developer name from appearing for every user.

## Voice note to tasks, events, and reminders

### Step-by-step behavior

1. Save a voice recording on the Voice notes screen.
2. Select **Create task** or **Add event** on that note.
3. Review the proposed title, enter optional notes, choose date/time, and set a reminder offset (none, at time, 5, 10, 30, or 60 minutes before).
4. Save. The task enters the shared task store and appears in Task Manager and Calendar on its due date. Events enter the shared events store and appear in Calendar/Event Organiser.
5. If a reminder time is chosen, the app asks for notification permission. Permission grant enables reminders and runs the shared reminder sync; denial still saves the item without promising a notification.
6. The note shows that its task or event has been created, and `sourceVoiceNoteId` prevents duplicate records if the action is repeated.

Task Manager also has a **Task notes (optional)** field. Notes are serialized with each task and displayed under that task in Calendar. Existing tasks remain readable because absent `notes` values default to an empty string.

### Code paths and explanation

- `lib/screens/voice_notes_screen.dart`: `_scheduleNote` displays the editable schedule dialog, requests notification permission only when a future reminder is chosen, then calls the store's task/event creation method. The title is copied from the note. The recorded audio is not transcribed; the dialog explicitly says to review the title and add details.
- `lib/services/taskforce_data_store.dart`: `createTaskFromVoiceNote` and `createEventFromVoiceNote` check the source voice note ID, create a calendar item once, and call `saveTasks`/`saveEvents`. Those existing save methods persist locally and call `syncReminders()`.
- `lib/models/event_item.dart`: optional `sourceVoiceNoteId` is persisted for duplicate protection. Old event JSON still loads because this property is optional.
- `lib/main.dart`: task form stores notes on `_TaskEntry`; `toJson` persists them and `fromJson` supplies an empty default for older tasks.
- `lib/screens/calendar_screen.dart`: dated tasks are already listed on the month calendar; their tile now displays notes and explicit reminder status.
- `lib/services/reminder_service.dart`: existing shared scheduler is reused. Events use `reminderAt`; tasks use explicit `reminderAt` or due-date-at-9-AM fallback. Web and desktop reminders are foreground timers (the app needs to remain open); mobile uses native local notifications. No external Google/Outlook calendar account is connected by this change.

### Implementation sequence

1. Add optional source-note linkage to `EventItem` while keeping old serialized records compatible.
2. Add idempotent task/event creation methods to the shared store so all screens read the same local calendar data.
3. Add the confirmation dialog and two actions to every saved voice note card.
4. Request reminder permission on user action, enable the existing preference after grant, and let the normal store save trigger notification sync.
5. Add a task-notes field to Task Manager and render it in Calendar.
6. Document transcription, external calendar, and foreground notification limitations explicitly.

## Task Management screen reference implementation

The Flutter `TaskManagerScreen` has been rebuilt to follow the supplied phone screen composition:

1. A centered responsive canvas uses a 430 px maximum width on desktop and fills phone width on mobile.
2. A purple gradient toolbar reproduces the compact top action strip.
3. A date card renders the current month in a 5-row calendar; tapping a date highlights it and changes which date the **Daily task** action uses.
4. The blue **Task management** card presents the eight requested actions: New task, Scheduled task, Voice notes, Events, Daily task, Monthly view, Daily view, and Calendar.
5. **New task** opens a dialog for title and optional notes, then saves through the shared `TaskForceDataStore` with the selected day as due date. Other actions route to the existing calendar, voice-note, and event screens or show that day's task list.
6. The graphic card reuses the existing Task Force artwork and overlays the requested “TIME, TASKS, EVENTS, AND REMINDERS TOGETHER” caption.
7. A fixed gold bottom navigation marks **Tasks** selected and routes Home, Settings, and Login. The same Tasks destination remains available from Home.
8. Existing tasks appear below the reference composition when present, with completion checkboxes.

Code is in `C:\Users\phddo\taskforce_app\lib\main.dart`, in `TaskManagerScreen` / `_TaskManagerScreenState`. Formatting ran and Dart analysis reported no issues. The calendar items, menu actions, artwork and layout are implemented in Flutter widgets so the view remains interactive and responsive instead of being a static screenshot.

## Calendar views and Task Management view shortcuts

The calendar now has four real view modes selected by the Day / Week / Month / Year segmented control in `lib/screens/calendar_screen.dart`.

1. `CalendarScreen.initialView` accepts `daily`, `weekly`, `monthly`, or `yearly`, and optional `initialDate` seeds the selected date. Existing routes without a valid view fall back to monthly.
2. `daily` shows the selected date with previous/next-day controls; the shared agenda below lists that date's tasks and events.
3. `weekly` derives Monday as the start of the selected week, displays seven selectable day cells, and provides previous/next-week controls. The agenda below follows the selected day.
4. `monthly` uses the existing month grid and month navigation. Activity dots indicate dates with tasks or events.
5. `yearly` shows twelve month tiles with activity counts and year navigation. Selecting a month switches to its monthly calendar.
6. Task Management now includes Monthly view, Weekly view, Yearly view, Daily view, and Daily task shortcuts. The daily shortcuts pass the date selected in its compact calendar. Daily task opens that day's task list; Daily view opens the full calendar agenda for that date.
7. Calendar and task records still come from `TaskForceDataStore`, so the four layouts are alternative views of the same local tasks and events.

The screen state (`_view`, `_selected`, `_month`) controls view selection and navigation. `_calendarView()` selects the view widget; `_weekView`, `_monthGrid`, and `_yearView` render the relevant date ranges; `_dayCell` changes the focused date. Task Management navigation is implemented in `_openTaskMenu` in `lib/main.dart`.

Verification: Dart formatting completed. `dart analyze lib/main.dart lib/screens/calendar_screen.dart` found no errors; one style lint was corrected with a null-aware collection element.

## Expanded reminder options

A shared `ReminderOffsetPicker` now provides **No reminder**, **At scheduled time**, 5/10/30 minutes, 1 hour, **8 hours**, 1 day, **1 week**, **1 month**, and **Custom**. Custom allows a positive integer from 1–999 and units of minutes, hours, days, weeks, or months.

1. `lib/widgets/reminder_offset_picker.dart` defines `ReminderOffset`, its preset values, the reusable dropdown, and the custom amount/unit dialog.
2. `ReminderOffset.before(scheduled)` converts the choice into the reminder timestamp saved in the item. Month offsets use calendar month arithmetic and clamp the day to the last valid day (for example, one month before March 31 becomes February 28/29); other units use `Duration`.
3. Calendar event creation, Calendar task creation (using 9:00 AM on the due date), Event Organiser, and voice-note task/event planning now use the same picker.
4. When a selected reminder is in the future, the app requests notification permission. A grant enables the existing `reminders_enabled` setting, and the normal store save syncs the scheduled reminder. A declined permission does not block saving the task/event.
5. `ReminderService` remains the delivery mechanism, so platform limitations are unchanged: on web/desktop, the app must stay open for foreground-timer notifications.

Dart analysis of the picker and all three reminder-creation screens completed with no issues.

## Task Management calendar responsiveness and daily routing

The Task Management mini-calendar is now a real, responsive date selector connected to saved tasks, events, and calendar views.

1. `_calendarMonth` controls the visible month; the left/right arrows move between months without losing the selected day.
2. The grid renders six complete weeks, so every month fits. Each date cell is an `InkWell` target across its full cell and visually distinguishes the selected date, dates in the current month, and adjacent-month dates.
3. A dot marks dates that contain a stored task or event. The TaskForceDataStore listener refreshes the mini-calendar when schedule data changes.
4. Selecting a date updates `_selectedDay` and changes the visible month when the selection is in an adjacent month. **New task** saves with this selected date.
5. The date/month heading opens Flutter's date picker for an arbitrary custom date. Choosing a date updates both the selection and month.
6. A compact selected-day agenda reports task and event counts and provides **Day view** and add-task shortcuts. **Daily task** opens the selected day's task list, while **Daily view** opens the shared CalendarScreen in daily mode with that same date. Monthly, weekly, and yearly shortcuts likewise receive the selected date.
7. The calendar remains constrained to a comfortable phone width and expands only to 430 px on larger screens; the surrounding page scrolls vertically on small viewports.

Implementation is in `lib/main.dart`: `_selectedDay`, `_calendarMonth`, `_chooseCustomDay`, `_selectedDayAgenda`, and `_calendarDate`. Formatting completed; `dart analyze lib/main.dart` reports no issues.

## Hot-reload date initialization crash fix

The Task Management mini-calendar's newly introduced date state could be uninitialized on a Flutter hot reload because hot reload preserves an existing `State` object rather than rebuilding it from scratch. That produced a web runtime TypeError when the calendar read `.year`.

The state now uses nullable backing fields (`_selectedDayValue`, `_calendarMonthValue`) with safe computed getters. If Flutter retains an older State instance and the new backing fields begin null, the getters derive the selected day/month from the current date instead of dereferencing an undefined value. Date selection still writes through the setters and preserves the chosen date through normal rebuilds.

Dart analysis of `lib/main.dart` reports no issues. If an already-running browser session retains stale code, a one-time hot restart refreshes the complete State tree.

## Present-day task agenda highlight

The Task Management selected-day agenda card switches to an orange background with reddish text only when (a) the selected date is today and (b) at least one task is due that day. Event-only days and other selected dates retain the regular navy card style. The date/task matching uses `DateUtils.isSameDay`, so task timestamps still match the local calendar day. Implemented in `_selectedDayAgenda` in `lib/main.dart`; Dart analysis reports no issues.
