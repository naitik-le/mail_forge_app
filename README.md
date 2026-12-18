<div align="center">

<img src="docs/hero-banner.svg" alt="MailForge Animated Banner" width="100%" />

<br />
<br />

<img src="assets/images/mail_forge_logo.png" alt="MailForge Logo" width="76" />

### Multi-Account Flutter Email Client (`IMAP` · `POP3` · `SMTP`)

<p>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-%5E3.10.7-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/State-Riverpod_3-0EA5E9?style=for-the-badge" alt="Riverpod 3" />
  <img src="https://img.shields.io/badge/Mail_Engine-enough__mail-2563EB?style=for-the-badge" alt="enough_mail" />
  <img src="https://img.shields.io/badge/Storage-SQLite_%2B_Secure_Vault-10B981?style=for-the-badge&logo=sqlite&logoColor=white" alt="SQLite" />
</p>

<p>
  <a href="#features">Features</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#tech-stack">Tech Stack</a> •
  <a href="#getting-started">Getting Started</a> •
  <a href="#project-structure">Project Structure</a>
</p>

</div>

<img src="docs/flow-divider.svg" alt="" width="100%" />

## Features

| Area | Capabilities |
| :--- | :--- |
| **Accounts & Discovery** | Multi-account management, server auto-discovery (`enough_mail`), TLS/SSL endpoint validation, secure credential storage |
| **Unified Inbox & Threads** | Unified or per-account inbox views, conversation thread grouping, pull-to-refresh, inline per-email star spinner |
| **Rich Email Reader** | Styled HTML + plain-text body rendering, expandable header details, unified attachment cards & preview sheet |
| **Search & Mailboxes** | Server + offline cache email search, folder/role filters (`Inbox`, `Sent`, `Drafts`, `Archive`, `Trash`), bulk actions |
| **Smart Compose** | Plain Text & `HTML + Plain` format modes, live HTML preview sheet, reply/forward quote card, attachment picker, SQLite drafts |
| **Offline-First Sync** | Cached headers/bodies in SQLite, offline action queue replay on reconnect, background sync status & local notifications |

<img src="docs/flow-divider.svg" alt="" width="100%" />

## Architecture

MailForge follows a **feature-first Clean Architecture** powered by **Riverpod** providers and **SQLite** offline persistence.

```mermaid
flowchart LR
    UI["Presentation Layer\nScreens · Widgets · Riverpod Notifiers"]
    DOM["Domain Layer\nEntities · Thread Grouper · Validators"]
    DATA["Data Layer\nRepositories · SQLite Cache · Offline Queue"]
    SVC["Platform & Mail Services\nenough_mail (IMAP/SMTP/POP3) · Secure Vault · Notifications"]

    UI --> DOM
    UI --> DATA
    DATA --> DOM
    DATA --> SVC
```

<img src="docs/flow-divider.svg" alt="" width="100%" />

## Tech Stack

| Package | Purpose |
| :--- | :--- |
| `flutter_riverpod` | Reactive state management & provider dependency injection |
| `enough_mail` | IMAP (with IDLE), POP3, SMTP MIME composition & server discovery |
| `sqflite` & `path` | Local persistence for accounts, messages, bodies, drafts & offline queue |
| `flutter_secure_storage` | Encrypted storage for account passwords & OAuth credentials |
| `connectivity_plus` | Live network monitoring & offline status overlay |
| `file_picker` | Compose attachment selection & size/type validation |
| `flutter_local_notifications` | New-mail & sync notifications |
| `logger` | Structured diagnostic logging across sync, inbox & SMTP pipelines |

<img src="docs/flow-divider.svg" alt="" width="100%" />

## Getting Started

<details open>
<summary><strong>Setup & Run Commands</strong></summary>

```bash
# 1. Clone the repository
git clone https://github.com/naitik-le/mail_forge_app.git
cd mail_forge_app

# 2. Install Flutter packages
flutter pub get

# 3. Verify static analysis
flutter analyze

# 4. Run tests
flutter test

# 5. Launch the app
flutter run
```

</details>

<img src="docs/flow-divider.svg" alt="" width="100%" />

## Project Structure

<details>
<summary><strong>Expand workspace layout</strong></summary>

```text
mail_forge/
├── assets/images/             # App logo & branding assets
├── docs/                      # Animated SVG visuals for README
├── lib/
│   ├── app/                   # Root MaterialApp & named route generator
│   ├── core/                  # Theme, constants, validation, database & utilities
│   ├── features/
│   │   ├── accounts/          # Account setup, auto-discovery & management
│   │   ├── compose/           # Composer, recipient chips, HTML preview & drafts
│   │   ├── inbox/             # Unified inbox, threads, HTML viewer & search
│   │   ├── setting/           # App & sync settings
│   │   └── sync/              # Background sync engine & offline action queue
│   └── services/              # Email protocol engine, security vault & notifications
├── test/                      # Unit & widget test suites across all features
└── pubspec.yaml               # Dependencies & SDK configuration
```

</details>

<div align="center">
  <sub>Built with Flutter · Designed for clean multi-account email workflows</sub>
</div>
