# Task Reminder

A voice-first task reminder and notes app for Android and iPhone, built with Flutter.

## What it does (phase 1)

- **Say a task**: "Pay electricity bill tomorrow at 5 pm", "Pay tuition fee from
  1st to 3rd of every month at 10 am", "Drink water every hour".
- **Rings until done**: each task rings at its time, then again every
  15 / 30 / 60 minutes (your choice, per task or in Settings) until you mark it done.
- **Bright full-screen alarm** with Done and snooze buttons, shown over the lock screen.
- **Answer by voice**: the alarm reads the task aloud, then listens. Say "done",
  "later", or "remind me in 1 hour". Bengali replies like "হয়ে গেছে" also work.
- **Repeating schedules**: daily, chosen weekdays, or a range of days every month.
- **Notes** with headings, checklists, bullets, bold, tags, pinning, search and
  dictation. Any line of a note can become a task.
- **Done list** of everything you have finished.

## Coming next

Calling for your approved group, quiet mode while driving or on a call,
reading Gmail and WhatsApp for schedules, and iPhone alarms through Apple's AlarmKit.

## Building

- Every push builds an Android APK on GitHub Actions (see the **Build**
  workflow; download `task-reminder-apk` from the run).
- Locally: `flutter pub get && flutter test && flutter build apk`.
- iPhone: needs an Apple Developer account for signing. CI checks that the iOS
  app compiles without signing.

## Code map

- `lib/voice_parser.dart`: turns dictated sentences into tasks, and alarm replies into commands
- `lib/schedule.dart`: date maths for repeating tasks
- `lib/app_state.dart`: tasks, notes, done list and alarm scheduling
- `lib/services/`: database, settings, alarms, speech
- `lib/screens/`: UI
