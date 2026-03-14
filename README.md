# 🎓 SRM Secure Exam App

[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com)
[![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)

A comprehensive, secure, and robust mobile examination system designed for **SRM University**. Built with **Flutter** and **Supabase**, this app ensures exam integrity through advanced anti-cheating mechanisms while providing a seamless experience for students, teachers, and administrators.

---

## 🚀 Project Overview

The **SRM Secure Exam App** is an all-in-one solution for conducting internal examinations. It bridges the gap between traditional paper-based exams and modern digital assessments by ensuring high reliability, offline resilience, and strict monitoring.

---

## ✨ Key Features

### 👨‍🎓 Student Module
- **Secure Exam Interface:** A clean, focused environment for answering MCQs and descriptive questions.
- **Timed Assessments:** Real-time countdowns with auto-submission on timeout.
- **Exam History & Review:** Students can view their previous attempts and review corrected answers.
- **Offline Resilience:** Auto-saves answers locally to prevent data loss during network fluctuations.
- **Late Join Calculation:** Automatically adjusts remaining time for students who join late.

### 👩‍🏫 Teacher Module
- **Exam Management:** Create, edit, and schedule exams with ease.
- **Question Bank:** Add questions manually or via bulk upload.
- **Live Monitoring:** Real-time tracking of student progress and potential cheating alerts.
- **Attendance Tracking:** Digital attendance records for every exam session.
- **Analytics & Results:** Instant result generation with Excel export functionality.

### 🔑 Admin Module
- **User Management:** Onboard and manage faculty (Teachers) and students.
- **Academic Mapping:** Link faculty to specific classes, sections, and subjects.
- **Dashboard:** High-level overview of active exams, student participation, and system health.

---

## 🛡️ Anti-Cheating & Security
- **🚫 Screenshot & Screen Recording Blocking:** Prevents students from capturing exam content (Limit: 3 attempts before warning/action).
- **🚨 App-Switch Detection:** Detects when a student leaves the app; triggers warnings and potential auto-submission (Limit: 5 switches allowed).
- **🔄 Question Shuffling:** Unique question sequences for every student to prevent peer-to-peer copying.
- **📱 Lifecycle Detection:** Monitors app state (background/foreground) to ensure the student remains focused.

---

## 🛠️ Tech Stack
- **Frontend:** [Flutter](https://flutter.dev) (Dart)
- **Backend/Database:** [Supabase](https://supabase.com) (PostgreSQL)
- **Authentication:** Supabase Auth (Role-based access)
- **State Management:** Provider/Hooks (depending on implementation)
- **Local Storage:** SQLite / Shared Preferences for offline data.
- **Reporting:** Excel library for result exports.

---

## 📱 App Demo

<p align="center">
  <img src="demo/screenshot_1.png" width="22%" alt="Login/Splash" />
  <img src="demo/screenshot_2.png" width="22%" alt="Dashboard" />
  <img src="demo/screenshot_3.png" width="22%" alt="Exam Interface" />
  <img src="demo/screenshot_4.png" width="22%" alt="Results" />
</p>

> *Note: Add your actual screenshots in the `assets/screenshots` folder and update the paths above.*

---

## ⚙️ Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone https://github.com/your-repo/examapp.git
   cd examapp
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Supabase Configuration:**
   - Create a project on [Supabase](https://supabase.com).
   - Update the `url` and `anonKey` in `lib/main.dart`:
     ```dart
     await Supabase.initialize(
       url: 'YOUR_SUPABASE_URL',
       anonKey: 'YOUR_SUPABASE_ANON_KEY',
     );
     ```

4. **Run the app:**
   ```bash
   flutter run
   ```

---

## 📂 Project Structure
```text
lib/
├── admin/    # Admin dashboard & User management
├── auth/     # Login & Role selection
├── core/     # Theme, Constants, & Shared utilities
├── exam/     # Common exam logic & Models
├── student/  # Student-specific screens & Logic
├── teacher/  # Teacher-specific screens & Logic
└── main.dart # Entry point
```

---

---

*Developed for SRM University*
