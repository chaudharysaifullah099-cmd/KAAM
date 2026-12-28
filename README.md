
# KAAM – Connecting People, Creating Opportunities

KAAM is a Flutter-based task management and service marketplace application that connects clients with skilled workers. Clients can post tasks, receive offers, hire workers, track job progress, and review completed work. Workers can explore available tasks, submit offers, manage jobs, and build their professional profiles.

The platform includes an Admin Dashboard for managing users, workers, tasks, and platform activities.

##  Features

### 👤 Client Module
- User registration and login.
- Create, edit, and manage tasks.
- Browse worker offers.
- Accept or reject offers.
- Track task and job status.
- Chat with workers.
- Receive in-app notifications.
- Submit reviews and ratings.

### 👷 Worker Module
- Worker registration and profile management.
- Browse available tasks.
- View task details.
- Submit job offers.
- Manage accepted jobs.
- Track earnings.
- Chat with clients.
- Receive notifications.
- Worker verification and Admin approval system.

### 🛡️ Admin Module
- Admin dashboard.
- Manage users and workers.
- Review worker verification requests.
- Approve or reject workers.
- Manage and review tasks.
- Monitor platform activities.

## 🛠️ Technologies Used

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform UI development |
| Dart | Application programming language |
| Firebase Authentication | User authentication |
| Cloud Firestore | Database and real-time data |
| Firebase Security Rules | Database access control |
| Cloudflare Workers | Backend API operations |
| Git & GitHub | Version control |

## 💬 Chat & Notifications

- Firebase Cloud Firestore stores chat messages.
- In-app notifications are stored in Firestore.
- User-specific notification records.
- Chat and notification data access is controlled through security rules.

##  Security

- Firebase Authentication.
- Role-based access control.
- Firestore Security Rules.
- Admin-controlled worker approval.
- Protected worker functionality.
- Secure backend API authentication.

## 📱 Application Architecture

KAAM follows a modular architecture with separate Client, Worker, and Admin modules.

```text
KAAM
│
├── Client Module
│   ├── Task Management
│   ├── Offers
│   ├── Chat
│   └── Reviews
│
├── Worker Module
│   ├── Browse Tasks
│   ├── Submit Offers
│   ├── My Jobs
│   └── Earnings
│
├── Admin Module
│   ├── User Management
│   ├── Worker Approval
│   └── Task Management
│
└── Backend
    ├── Firebase Authentication
    ├── Cloud Firestore
    ├── Firestore Security Rules
    └── Cloudflare Workers
```

## ⚙️ Installation & Setup

### Prerequisites
- Flutter SDK
- Dart SDK
- Android Studio or VS Code
- Firebase project
- Git

### Clone Repository

```bash
git clone https://github.com/chaudharysaifullah099-cmd/KAAM.git
```

### Navigate to Project

```bash
cd KAAM
```

### Install Dependencies

```bash
flutter pub get
```

### Run Application

```bash
flutter run
```

## Testing

Run Flutter static analysis:

```bash
flutter analyze
```

Run application tests:

```bash
flutter test
```

 Project Objective

The main objective of KAAM is to provide a digital platform where clients can easily find skilled workers and workers can discover employment opportunities. The application aims to simplify task management, improve communication, and provide a structured and secure service marketplace.

##  Development

Developed as a Software Engineering project using Flutter, Dart, Firebase, and Cloudflare Workers.

##  Project Status

Under active development.

---

**KAAM – Connecting People, Creating Opportunities.**

