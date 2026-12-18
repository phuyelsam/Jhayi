# ZenPath Privacy Policy

**Effective Date:** December 18, 2026

ZenPath is designed from the ground up to keep your meditation practice private on your device.

## 1. Data Not Collected
ZenPath does not require an account, does not contain third-party advertising or analytics SDKs, and does not transmit your practice logs, notes, voice transcripts, or health data to any external server.

## 2. Practice Journal & On-Device Storage
All meditation sits, breathwork sessions, reflections, personal notes, and optional safety preferences are stored exclusively in a local database on your device.

## 3. Microphone & On-Device Speech Recognition
If you opt in to hands-free eyes-closed voice whispers:
- ZenPath uses Apple's on-device speech recognition (`SpeechAnalyzer` / `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true`).
- If on-device speech recognition is unavailable for your language on your device, voice listening stays disabled — audio is never silently sent to external servers.
- Spoken commands are matched ephemerally in memory and are never saved to disk or shared.

## 4. Apple Health (Write-Only)
If you choose to enable Apple Health integration:
- ZenPath requests **write-only** permission for Mindful Minutes (and optional post-sit State of Mind entries).
- ZenPath never requests read access to your Apple Health records.
- Only your exact active sit intervals (excluding paused time) are written to Apple Health.
- Deleting a sit (or deleting all data in Profile) also deletes the Mindful Minutes samples written by ZenPath.
- ZenPath never stores personal health information in iCloud.

## 5. System Bells & Crash Diagnostics
- If you enable Notifications or AlarmKit, iOS uses local scheduling solely to ring your meditation end bell on time.
- ZenPath registers for Apple's system MetricKit crash/energy payloads locally on-device with zero personally identifiable data.

## 6. Retention, Export & Deletion
Your data stays on your device until you remove it. At any time in **Profile**, you can:
- Export your complete journal as JSON or CSV.
- Delete any individual sit or permanently delete all practice data.

## 7. Health Disclaimer
ZenPath is a contemplative practice tool and is not medical advice, therapy, diagnosis, or clinical treatment.
