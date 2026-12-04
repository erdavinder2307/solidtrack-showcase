<p align="center">
  <img src="docs/media/banner.jpg" alt="SolidTrack: strength, cardio and nutrition tracking with an AI coach, on iPhone and Apple Watch" width="100%">
</p>

# SolidTrack

<p>
  <a href="https://apps.apple.com/app/id6751640011"><img alt="Download on the App Store" src="https://img.shields.io/badge/App_Store-Download-0D96F6?logo=apple&logoColor=white"></a>
  <img alt="iPhone and Apple Watch" src="https://img.shields.io/badge/iPhone_%2B_Apple_Watch-000000?logo=apple&logoColor=white">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white">
  <img alt="SwiftUI" src="https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white">
  <img alt="Firebase" src="https://img.shields.io/badge/Firebase-DD2C00?logo=firebase&logoColor=white">
</p>

A strength, cardio and nutrition tracker for iPhone, with an Apple Watch companion and an AI coach.

Made by Solidev Electrosoft, a small product studio in India: https://solidevelectrosoft.com

> This repository is a showcase. The product code is private. Here you will find what the product does,
> how it is built, how our team works, and one small open-source sample module.

## Get the app

- App Store (iPhone and Apple Watch): https://apps.apple.com/app/id6751640011

## Screenshots

Real screens from the iPhone app.

<p align="center">
  <img src="docs/media/screens-training.jpg" alt="Workout history, logging sets, and Focus Mode" width="100%">
</p>
<p align="center">
  <img src="docs/media/screens-timer-library-nutrition.jpg" alt="Rest timer, exercise library, and AI meal logging" width="100%">
</p>

## See it in action

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/media/demo-focus-mode.gif" alt="Logging a set in Focus Mode, then the rest timer" width="260"><br>
      <b>Focus Mode</b><br>Log a set, then the rest timer starts.
    </td>
    <td align="center" width="50%">
      <img src="docs/media/demo-meal-logging.gif" alt="Describing a meal and getting its nutrition" width="260"><br>
      <b>AI meal logging</b><br>Describe a meal; the numbers come from the food database. (Waits sped up.)
    </td>
  </tr>
</table>

## What it does

Based on the product source, November 2026:

**Training**

- **Workout logging**: build a workout from the exercise library, then log sets, reps and weight.
- **Focus Mode**: one exercise at a time, big controls, screen kept awake while you lift.
- **Rest timer that does not freeze**: computed from the clock, not from ticks, with a local notification when the rest ends, even if the phone is locked.
- **Outdoor cardio** with GPS distance.
- **Exercise library** with short demonstration videos.
- **Calendar and plans**: a calendar, a unified timeline and recurring weekly plans.
- **Reminders**: scheduled workout reminders.

**Progress**

- **Analytics and personal records** per exercise, and a muscle-group heatmap on a body diagram.
- **Body measurements** and **goals** with a step-by-step goal wizard.
- **Export and share**: workout history as CSV or PDF, progress as Excel, and branded share cards.

**AI coach**

- **Coach chat**: an agent that can read your workout history, recovery and goals, and can propose a workout plan or meal plan, adjust your next workout, flag a plateau or schedule a deload. In chat, every change it proposes waits for your confirmation.
- **Weekly review**: the coach also runs on a schedule, explains each decision with a reason you can rate, and can send a coaching notification.
- **AI workout builder** and **progress analysis**.

**Nutrition**

- **Food search** over a bundled database of more than 7,000 USDA foods, plus packaged foods from Open Food Facts.
- **Barcode scan**, **nutrition-label scan** and **meal photo**. The AI identifies foods and amounts; calorie and nutrient figures come from the food database, not from the model.
- **Your own recipes**, built from database ingredients, and **AI meal plans**.

**Apple Watch and Apple Health**

- **Watch app**: pick a workout on the wrist, log sets with the Digital Crown, rest timer, live heart rate, a muscle heatmap and a workout summary. Sets logged while the phone is out of reach are queued and synced later.
- **Apple Health**: finished workouts are written to Health; weight and body-fat readings can be read from it.

**Account**

- **Sign in with Apple, Google or email.**
- **Light and dark themes.**
- **Free and paid plans**, sold as in-app subscriptions.

## Architecture

```mermaid
flowchart LR
    subgraph Devices
        WATCH["Apple Watch app<br/>SwiftUI, HealthKit"]
        APP["Mobile app<br/>Flutter, Riverpod,<br/>Hive (local cache)"]
        HEALTH["Apple Health"]
    end

    subgraph Firebase
        AUTH["Firebase Auth<br/>Apple, Google, email"]
        FS[("Cloud Firestore<br/>security rules")]
        STORE["Cloud Storage"]
        FCM["Cloud Messaging"]
        CRASH["Crashlytics"]
        RC["Remote Config"]
        subgraph FN["Cloud Functions (TypeScript, Node 22)"]
            GW["AI gateway<br/>one callable, schema-checked output,<br/>provider failover, rate limits, cost tracking"]
            COACH["AI coach agent<br/>chat + scheduled runs,<br/>Firestore tools"]
            SUB["Subscription webhooks"]
            ADM["Admin functions"]
        end
    end

    AI["AI model APIs<br/>(several providers, in order)"]
    FOOD["Open Food Facts<br/>(packaged foods)"]
    PAY["In-app subscription service"]
    PORTAL["Admin portal<br/>React (internal)"]

    WATCH <-- "WatchConnectivity" --> APP
    WATCH --> HEALTH
    APP <--> HEALTH
    APP --> AUTH
    APP <--> FS
    APP --> STORE
    FCM --> APP
    APP --> CRASH
    RC --> APP
    APP -- "callable" --> GW
    APP -- "callable" --> COACH
    APP --> FOOD
    APP --> PAY
    GW --> AI
    COACH --> AI
    COACH <--> FS
    PAY --> SUB
    SUB --> FS
    PORTAL --> ADM
    ADM --> FS
```

Design rules that run through the code:

- **No model keys in the app.** Every AI call goes through Cloud Functions; provider keys live only on the server.
- **A model never produces an authoritative number.** Models identify and suggest; figures come from a database or from the user.
- **Wall-clock time, never accumulated ticks.** Every timer derives from absolute timestamps, because phones and watches suspend apps. The [sample module](sample/) shows the pattern.
- **Logged history is immutable.** A logged meal or workout keeps its own copy of the figures, so later edits cannot rewrite the past.

## Tech stack

| Layer | Technology | Version |
|---|---|---|
| Mobile | Flutter (pinned with FVM) | 3.44.6 |
| Mobile | Dart SDK | ^3.8.1 |
| Mobile | Riverpod (state) | 2.6 |
| Mobile | Hive CE (local storage) | 2.19 |
| Mobile | fl_chart, table_calendar | 1.0 / 3.1 |
| Mobile | health (Apple Health), geolocator (GPS) | 13.1 / 13.0 |
| Mobile | mobile_scanner (barcodes), video_player | 7.4 / 2.10 |
| Mobile | pdf, excel, csv (exports) | 3.11 / 4.0 / 6.0 |
| Mobile | flutter_local_notifications | 19.4 |
| Mobile | purchases_flutter (in-app subscriptions) | 10.15 |
| Watch | SwiftUI, HealthKit, WatchConnectivity | watchOS |
| Backend | Firebase Auth, Cloud Firestore, Cloud Storage, Cloud Messaging, Crashlytics, Remote Config | FlutterFire 4.x core |
| Backend | Cloud Functions for Firebase (TypeScript, Node 22) | firebase-functions 7.4 |
| Backend | zod (schema validation of AI output) | 3.23 |
| AI | Anthropic SDK, AWS Bedrock runtime, Gemini (behind one gateway) | - |
| Admin | React, Vite, TypeScript, React Router | 19 / 8 / 6 / 7 |
| Tests | flutter_test, mockito, integration_test (app); unit tests (functions) | - |
| Builds | Xcode Cloud to TestFlight; fastlane for manual builds | - |

## How we build

SolidTrack is built by Solidev Electrosoft with an AI-assisted team. Each team member is an AI with one role:

- **Asha**, AI project manager
- **Arjun**, AI developer: picks up a ticket and opens a draft pull request
- **Kabir**, AI pull request reviewer
- **Meera**, AI tester
- **Naina**, AI growth lead

A person, Davinder, approves and merges every change. Nothing reaches production without that approval.

Team activity: https://github.com/erdavinder2307/ai-team-stats

## Sample module

[`sample/`](sample/) holds one small, self-contained Dart module: a **wall-clock rest timer**.
A running timer stores only the moment it ends; remaining time is always `endsAt - now`.
It handles a deadline that passed while the app was suspended (completion fires exactly once),
pause and resume, +/- time, a clock moved backwards, and saving to disk across an app restart.
30 unit tests. Written fresh for this showcase; it is not product code.

```bash
cd sample
dart pub get
dart test
```

## License

The code in `sample/` is released under the [MIT License](LICENSE).
SolidTrack itself, its name, design and source code, is proprietary to Solidev Electrosoft and is not covered by this license.
