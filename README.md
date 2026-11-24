# Vedic Dharma

## 1. Project overview

Vedic Dharma is a university mobile application for accessing Vedic learning materials and supporting personal prayer practice. It combines a Flutter interface, Firebase services and separate Python backends for VedaBot, Qwen inference and content importing.

Administrative screens let authorised users manage the resources available in the application. Content availability depends on the configured Firebase project and its data.

## 2. Main features

- Email/password registration, sign-in and password reset.
- Google sign-in through Firebase Authentication.
- Mantra and bhajan libraries, with searchable mantras and mantra groups.
- Prayer sets and guided prayer playback.
- Festival information and a calendar.
- PDF resources, including a bundled Sandhya and Hawan book.
- Audio recordings linked to learning content.
- Offline downloads for selected PDFs and audio recordings.
- Pronunciation practice through recording and replaying the user's voice.
- Saved resources, reminders and learning-progress views.
- Theme and language preferences.
- VedaBot conversations with locally saved chat history.
- Administrative content management, audio uploads and import review.

Pronunciation recording and replay are implemented. Automatic speech-recognition assessment is not established by the current mobile practice screen.

## 3. Technologies used

| Area | Technologies |
|---|---|
| Application | Flutter and Dart |
| Accounts and data | Firebase Authentication, Cloud Firestore and Firebase Storage |
| Audio | `just_audio` for playback and `record` for practice recordings |
| Device storage and settings | `path_provider`, local files and `shared_preferences` |
| Notifications | `flutter_local_notifications` and `timezone` |
| Python APIs | FastAPI, Uvicorn and Pydantic |
| Retrieval and classification | scikit-learn, TF-IDF and Joblib |
| Neural ranking and generation | PyTorch, Hugging Face Transformers and Qwen |
| Document processing | pypdf, python-docx, Poppler and Tesseract |
| Cloud backend components | Google Cloud Run and Cloud Tasks |

The repository also contains Firebase Functions scaffolding. Its example HTTP function is commented out.

## 4. Application architecture

The Flutter code is organised into screens, services, models, widgets and theme files.

Screens provide the interface. Services handle Firebase access, backend requests, audio, local files and preferences. Models represent resources such as mantras, recordings, festivals and prayer sets.

State is managed within widgets and through shared values such as application-wide preference notifiers. Firestore streams update relevant screens when stored content changes.

At startup, the app initialises Firebase, Google sign-in, notifications and saved preferences. The authentication gate then selects the initial screen.

The content import backend is separate from VedaBot. It accepts pasted text or uploaded files and creates candidates for administrative review. Its processing combines deterministic parsing, classification, source retrieval, language detection and duplicate checks. PDF processing uses queued page batches, with OCR where appropriate. Reviewed candidates can then be published to content collections.

## 5. VedaBot and Qwen

### VedaBot API

`ml/vedabot/` contains the conversational backend. Its FastAPI application provides:

- `GET /health`
- `POST /vedabot/chat`
- `POST /vedabot/reset`
- `POST /vedabot/pronunciation/transcript-check`

Sessions are held in the API process's memory. Flutter saves chat history separately on the device; saved chats do not make server conversation state persistent.

The transcript-check endpoint compares supplied text. It does not itself perform speech recognition.

### Retrieval and evidence validation

VedaBot uses intent and response-policy models, local content records and a TF-IDF retrieval index. A neural evidence ranker can reorder retrieved passages. The backend also includes web-retrieval support.

Evidence-selection rules and validators check the material used for answers. Qwen can generate an answer from selected evidence, followed by validation and an additional support check. The code includes a stricter retry and deterministic fallback paths.

These checks reduce unsupported responses but do not guarantee correctness. Answer quality still depends on the available sources, corpus and models.

The retrieval vectorizer, matrix and ordered corpus must be kept as a compatible set. Removing or reordering corpus entries independently can invalidate the mapping between matrix rows and documents.

**A source-only public distribution is not independently runnable as a complete VedaBot installation without its compatible runtime artefacts.** These also include intent and policy models, raw records for entity resolution, and the checkpoint and tokenizer needed for neural evidence ranking.

### Separate Qwen inference service

`ml/qwen_api/` provides `GET /health` and `POST /generate` for `Qwen/Qwen2.5-1.5B-Instruct`.

This service requires CUDA and loads local model files from `MODEL_PATH`. Its Dockerfile supplies a CUDA-enabled PyTorch base and downloads the model during image construction.

VedaBot uses remote inference when `VEDABOT_QWEN_URL` is configured. Otherwise, its local generator loads Qwen, using Apple MPS when available and CPU otherwise.

When running on Cloud Run, the remote client obtains a Google identity token. Ordinary local execution does not add equivalent authentication through that branch, so a private remote service may require additional local authentication arrangements.

## 6. Firebase integration

The application uses:

- **Firebase Authentication** for user accounts.
- **Cloud Firestore** for content, user records, import jobs and review candidates.
- **Firebase Storage** for uploaded PDFs, audio and administrative import files.

Content collections include mantras, bhajans, prayer sets, mantra groups, festivals, PDF resources, audio recordings and instructions. The import workflow also stores training examples.

The supplied rules distinguish signed-in users from administrators. Administrator permissions depend on the relevant user record.

Firebase client configuration is separate from private server credentials. Service-account keys, local environment files and operational exports must remain outside public distribution. Client configuration alone does not grant administrative access.

## 7. Project structure

```text
lib/
  main.dart
  firebase_options.dart
  models/
  screens/
    admin/
  services/
  theme/
  widgets/
assets/
  pdfs/
test/
  fixtures/
ml/
  vedabot/
  qwen_api/
  model_api/
  extraction_model/
functions/
android/
ios/
macos/
linux/
windows/
web/
firestore.rules
storage.rules
firebase.json
pubspec.yaml
pubspec.lock
```

`ml/extraction_model/` and scripts in `ml/vedabot/` support data preparation, exports, training and evaluation. They are not normal application startup steps and may write data or replace generated artefacts.

Platform directories are present, but their presence does not establish that every feature has been validated on every platform.

## 8. Setup and installation

### Flutter requirements

- Flutter with a bundled Dart SDK satisfying the current `^3.12.2` constraint.
- Platform tooling for the selected device or simulator.
- Access to the configured Firebase project, or a separately provisioned development project.
- Appropriate Firebase and Google sign-in client configuration.
- Relevant device permissions for recording, notifications and other enabled features.

From the Flutter project root:

```sh
flutter pub get
```

Use the existing dependency manifests and lockfiles. These instructions do not require dependency or SDK upgrades.

### Python requirements

Use separate environments for the services because their dependency files differ. The existing VedaBot runtime container uses Python 3.12; the content import Dockerfile uses Python 3.11. These identify runtime choices, not a tested compatibility guarantee for every local setup.

The content import service needs Poppler, Tesseract and the relevant OCR language data. Its Dockerfile includes English and Hindi OCR packages. The separate Qwen service needs compatible CUDA-enabled PyTorch, supplied by its container base rather than its requirements file.

Only load model artefacts from a trusted source. Runtime model files must be provisioned before starting the services that require them.

### Environment configuration

All values below are placeholders, not operational configuration.

| Name | Example placeholder | Purpose |
|---|---|---|
| `VEDABOT_BASE_URL` | `<REACHABLE_VEDABOT_BASE_URL>` | Flutter build-time VedaBot address, supplied through `--dart-define`. |
| `VEDABOT_QWEN_URL` | `<QWEN_SERVICE_BASE_URL>` | Optional remote inference address for VedaBot. |
| `MODEL_PATH` | `<LOCAL_QWEN_MODEL_DIRECTORY>` | Model and tokenizer directory for the Qwen service. |
| `PROJECT_ID` | `<PROJECT_ID>` | Firebase/Google Cloud project for the import service. |
| `FIREBASE_STORAGE_BUCKET` | `<STORAGE_BUCKET>` | Import service bucket; required at startup. |
| `TASKS_LOCATION` | `<TASKS_LOCATION>` | Cloud Tasks location. |
| `TASKS_QUEUE` | `<TASKS_QUEUE>` | Cloud Tasks queue. |
| `SERVICE_URL` | `<WORKER_SERVICE_BASE_URL>` | Import worker service URL and token audience. |
| `TASK_SERVICE_ACCOUNT` | `<WORKER_SERVICE_ACCOUNT_EMAIL>` | Expected Cloud Tasks identity. |
| `PDF_WORKER_PAGE_BATCH` | `<PAGE_BATCH_SIZE>` | Number of pages in a queued PDF batch. |
| `ALLOWED_ORIGINS` | `<COMMA_SEPARATED_ORIGINS>` | Browser origins permitted by the import API. |
| `GOOGLE_APPLICATION_CREDENTIALS` | `<PRIVATE_CREDENTIAL_FILE_PATH>` | Optional file-based credentials for Google client libraries. |
| `PORT` | `<LISTENING_PORT>` | Port used by the container startup commands. |

`K_SERVICE` is supplied by Cloud Run and read by the remote Qwen client. Setting it manually is not a substitute for authentication.

The inspected API entry points read process environment variables. Do not assume that a `.env` file loads automatically.

The Flutter import API URL is currently hard-coded in `lib/services/import_model_service.dart`; there is no equivalent build-time override. Firebase configuration and the Google sign-in client identifier are also project-specific. Changing `VEDABOT_BASE_URL` does not reconfigure these integrations.

The Firestore export script uses its own fixed service-account file path rather than the import API's credential setup. Review it separately before execution.

## 9. Running the application

The commands below describe development startup. They were not executed as part of the documentation update and do not provision or deploy cloud resources.

### Flutter

From the project root:

```sh
flutter devices
flutter run --dart-define="VEDABOT_BASE_URL=<REACHABLE_VEDABOT_BASE_URL>"
```

Use an address reachable from the selected device. A physical device's loopback address points to the device itself.

The application has a default deployed VedaBot address, but service availability is not guaranteed by this repository.

### Local VedaBot

After obtaining a compatible runtime artefact bundle, run from the project root:

```sh
cd ml/vedabot
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m uvicorn api:app --host 127.0.0.1 --port 8000
```

These activation commands use a POSIX shell. Use the equivalent environment activation command on other systems. Do not recreate an existing working environment unnecessarily.

Without remote inference configuration, first generation may download and load Qwen. CPU inference may be slow. Configuring a remote URL alone does not establish permission to access that service.

### Local content import API

Configure Firebase credentials, the bucket, Cloud Tasks, the worker identity and the environment variables listed above. Make these model files available relative to `ml/model_api/`:

- `models/vedic_content_router.joblib`
- `models/language_profile_classifier.joblib`
- `models/vedic_source_retriever.joblib`

Then run from the project root:

```sh
cd ml/model_api
python3.11 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m uvicorn main:app --host 127.0.0.1 --port 8001
```

The health endpoint is `/health`. Import analysis requires an administrator's Firebase token; worker requests require the configured Google identity.

Local API startup does not provide a self-contained offline import workflow. Analysis still requires the configured queue and a reachable, correctly authenticated worker. These commands also do not redirect the unchanged Flutter import client to the local API.

### Separate Qwen API

Prepare a CUDA-capable environment with compatible PyTorch, the service requirements and model files at `MODEL_PATH`. From `ml/qwen_api/`:

```sh
python -m uvicorn app:app --host 127.0.0.1 --port 8002
```

This service loads the model at startup and is not a CPU-only replacement for VedaBot's local generator.

## 10. Testing

Existing Flutter tests cover:

- Onboarding navigation and selected login/registration interactions.
- Input validation without creating live accounts or sending reset emails.
- Password visibility and selected screen layouts at a small viewport.
- Local preference persistence and reset behaviour.
- Prayer-set ordering, timing and selected item-resolution cases.
- Untitled mantra display titles.
- Audio recording selection, local/remote fallbacks and overlapping-request guards using fakes.
- Calendar reminder save/schedule outcomes, permission handling, expiry and notification cancellation using fakes and mocked channels.
- The bundled PDF's expected page count and searchable text.

`test/widget_test.dart` contains a minimal string assertion; it does not verify application startup.

From the project root:

```sh
flutter analyze
flutter test
```

Python includes model experiments and evaluation scripts. In particular, `test_qwen_brain.py` and `test_local_brain.py` load models and print generated outputs. They are not isolated assertion-based unit tests and may download models.

No new test results are claimed here. The existing Flutter tests do not establish live Firebase authentication, audio playback, cloud importing, deployment health or VedaBot answer quality.

## 11. Known limitations

- A fresh clone requires project-specific configuration and compatible runtime artefacts.
- Operational exports and corpora have not been cleared for public distribution; earlier commits also require a security review before publication.
- The retrieval matrix, vectorizer and corpus cannot safely be replaced independently.
- The Flutter import endpoint is hard-coded.
- VedaBot server sessions are process-local and lost on restart.
- Pronunciation practice supports recording and self-comparison; automatic assessment is not established by that screen.
- Offline support covers selected downloaded resources, not the whole application.
- Cloud features depend on connectivity, credentials and permissions.
- Model loading and inference can require substantial memory and startup time.
- Platform support and accessibility need broader verification.
- The VedaBot screen still needs a layout correction for short landscape viewports with large text.
- Calendar scheduling confirms platform acceptance, not delivery; operating-system timing can vary. Scheduling outcomes are not persisted as per-device notification status.
- Restart-stable notification IDs and reconciliation of saved reminders with pending device notifications remain separate improvements.
- Android release configuration currently uses debug signing.
- Reproducing the deployed backend requires further verification of the authoritative runtime source and dependencies.
- Documents, recordings, datasets and model artefacts need appropriate redistribution permission.

## 12. Future improvements

The following are proposals, not implemented features:

- Make service endpoints configurable without editing source.
- Add isolated API tests and broader integration coverage.
- Document a reproducible, versioned runtime artefact bundle.
- Provide an approved sample dataset and compatible models for public development.
- Review server-session persistence and lifecycle management.
- Expand platform and accessibility testing.
- Improve retrieval-quality and answer-grounding evaluation.
- Explore automated pronunciation feedback as a separate feature.
