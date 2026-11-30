# Architecture

Roofinity is one Flutter app with three dashboards (Buyer, Agent, Admin), a Firebase backend and a computer-vision model that runs on the phone. There is no custom server.

## Layers

| Layer | Where | Responsibility |
|---|---|---|
| Screens | `lib/buyer`, `lib/seller`, `lib/admin`, `lib/chat`, `lib/login`, `lib/splash` | UI and user flow for each role |
| Services | `lib/services` | Sign-in and roles, writing ads, favourites, FAQ matching |
| Utilities | `lib/utils` | AI check, Cloudinary upload, image compression, role routing |
| Shared UI | `lib/widgets` | Buttons, text fields, the "AI Verified Images" badge |
| Rules | `firestore.rules` | Who may read and write what |
| Model training | `ml` | Dataset preparation, training, evaluation, TFLite export |

## The AI check

`ImageAuthenticityService` is a singleton around one TensorFlow Lite interpreter.

1. **Load.** The model is loaded when the upload screen opens, and its input is checked to be `float32 [1, H, W, 3]`. A failed load can be retried.
2. **Queue.** Checks run one after another, so two uploads can never share the interpreter at the same time.
3. **Score.** Decoding, EXIF rotation, resizing and inference happen in a background isolate. The isolate receives the interpreter's address, so the model is not loaded twice.
4. **Decide.** One photo above the threshold makes the whole ad `fake`. Any exception makes it `error`, and only `authentic` lets the upload continue.
5. **Record.** The scores, threshold and model version are saved on the ad, so the admin sees what the model saw.

Preprocessing must match training exactly: RGB, bilinear resize to 224×224, raw values from 0 to 255. Keras' EfficientNetB0 rescales internally. `ml/tests` checks that the Python preprocessing and the threshold stay in step with the app.

## Sign-in and roles

Roles live in `users/{uid}.role`. On start, the splash screen reads the role of the signed-in user and opens the matching dashboard. If the lookup fails because the phone is offline, the session is kept.

Agents enter a six-digit AKRA ID. It is checked for uniqueness after the account is created, because the rules only let signed-in users read profiles. A duplicate deletes the new account again.

## Security rules

| Collection | Read | Write |
|---|---|---|
| `users` | signed-in users | owner only; role, email and AKRA ID cannot be changed |
| `ads` | live ads for everyone signed in; own ads for agents; all for the admin | agents create as `Pending`; only the admin changes the status or deletes |
| `chats`, `messages` | the two participants | participants; messages cannot be edited or deleted |

`integration_test/support/seed_and_check_rules.py` checks these rules against the Firestore emulator.

## Testing

| Test | What it covers |
|---|---|
| `test/` | Verdict logic of the AI check |
| `ml/tests` | Preprocessing and threshold sync |
| `integration_test/` | The whole app on an Android emulator with local Firebase emulators, including the real model |

The screenshots in the README are taken by the integration test.
