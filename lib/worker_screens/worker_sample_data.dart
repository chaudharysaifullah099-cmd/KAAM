import '../auth/session.dart';

// Sample data used until Firebase is connected.

String get workerName =>
    UserSession.name.isEmpty ? 'Ali Ahmed' : UserSession.name;

String get workerFirstName =>
    UserSession.name.isEmpty ? 'Ali' : UserSession.firstName;

String get workerInitials =>
    UserSession.name.isEmpty ? 'AL' : UserSession.initials;

// The skills chosen on Set Up Profile, or sample skills if none were chosen.
List<String> get workerSkills {
  final dynamic raw = UserSession.skills;
  final list = raw == null ? <String>[] : List<String>.from(raw as Iterable);
  return list.isEmpty ? ['Design', 'IT Support', 'Writing'] : list;
}

int parseAmount(String value) =>
    int.tryParse(value.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

const taskCategories = [
  'Design',
  'IT Support',
  'Writing',
  'Tutoring',
  'Video Editing',
];

const kaamScore = <String, int>{
  'score': 92,
  'reliability': 94,
  'response': 87,
  'completion': 98,
  'verified': 6,
};

// Tasks posted by clients. 'km' is the distance from the worker.
const sampleOpenTasks = <Map<String, String>>[
  {
    'title': 'Design a Restaurant Menu',
    'category': 'Design',
    'due': 'Due in 5 days',
    'price': '2,000',
    'where': 'Lahore / Remote',
    'mode': 'Nearby',
    'km': '3.2',
    'client': 'Ayesha Khan',
    'posted': 'Posted 2 hours ago',
    'description':
    'I need a clean two-page menu for my small restaurant. I will share the food list and prices. Print-ready PDF at the end.',
  },
  {
    'title': 'Fix Laptop Software Issue',
    'category': 'IT Support',
    'due': 'Due in 2 days',
    'price': '1,500',
    'where': 'Nearby',
    'mode': 'Nearby',
    'km': '1.1',
    'client': 'Usman Raza',
    'posted': 'Posted 5 hours ago',
    'description':
    'My laptop is slow and some programs do not open. Need someone to check it, clean it and reinstall the software.',
  },
  {
    'title': 'Edit a Short Promotional Video',
    'category': 'Video Editing',
    'due': 'Due in 7 days',
    'price': '3,000',
    'where': 'Remote',
    'mode': 'Remote',
    'km': '',
    'client': 'Hira Tariq',
    'posted': 'Posted yesterday',
    'description':
    'A 60 second promo video for a clothing brand. Raw clips and music will be provided. Needs captions and simple transitions.',
  },
  {
    'title': 'Write 5 Product Descriptions',
    'category': 'Writing',
    'due': 'Due in 3 days',
    'price': '800',
    'where': 'Remote',
    'mode': 'Remote',
    'km': '',
    'client': 'Bilal Khan',
    'posted': 'Posted yesterday',
    'description':
    'Five short product descriptions in English for an online shop. About 80 words each.',
  },
  {
    'title': 'Math Tutor for Matric Student',
    'category': 'Tutoring',
    'due': 'Due in 4 days',
    'price': '2,500',
    'where': 'Sahiwal',
    'mode': 'Nearby',
    'km': '2.4',
    'client': 'Noor Fatima',
    'posted': 'Posted 2 days ago',
    'description':
    'Looking for a tutor for 10 sessions of Matric math. Evening time, at home or online.',
  },
  {
    'title': 'Poster for College Event',
    'category': 'Design',
    'due': 'Due in 6 days',
    'price': '1,200',
    'where': 'Sahiwal',
    'mode': 'Nearby',
    'km': '4.8',
    'client': 'Hamza Raza',
    'posted': 'Posted 2 days ago',
    'description':
    'A4 poster for a college sports event. Text and logo will be provided.',
  },
  {
    'title': 'Install Windows on 3 PCs',
    'category': 'IT Support',
    'due': 'Due in 1 day',
    'price': '2,000',
    'where': 'Sahiwal',
    'mode': 'Nearby',
    'km': '6.0',
    'client': 'Ayesha Siddiqui',
    'posted': 'Posted 3 days ago',
    'description':
    'Fresh Windows install and basic software on three office computers.',
  },
  {
    'title': 'Translate an Urdu Article',
    'category': 'Writing',
    'due': 'Due in 5 days',
    'price': '1,000',
    'where': 'Remote',
    'mode': 'Remote',
    'km': '',
    'client': 'Sara Malik',
    'posted': 'Posted 3 days ago',
    'description':
    'Translate a 700 word Urdu article into clear English.',
  },
];

// Open tasks are loaded from Firestore, with sample tasks as the fallback.
final List<Map<String, String>> openTasks =
    List<Map<String, String>>.from(sampleOpenTasks);

// The worker's own jobs (offers sent, active and finished).
const sampleJobs = <Map<String, String>>[
  {
    'title': 'Logo Redesign for Bakery',
    'status': 'In Progress',
    'price': '2,500',
    'client': 'Ayesha Khan',
  },
  {
    'title': 'Fix Printer Setup',
    'status': 'In Progress',
    'price': '1,000',
    'client': 'Usman Raza',
  },
  {
    'title': 'Write Website Content',
    'status': 'Pending',
    'price': '1,800',
    'client': 'Hira Tariq',
  },
  {
    'title': 'Restaurant Poster',
    'status': 'Completed',
    'price': '2,000',
    'client': 'Bilal Khan',
  },
  {
    'title': 'Install Windows',
    'status': 'Completed',
    'price': '1,500',
    'client': 'Noor Fatima',
  },
  {
    'title': 'Assignment Typing',
    'status': 'Completed',
    'price': '800',
    'client': 'Hamza Raza',
  },
];

// Shared by all worker screens until Firebase is connected.
final List<Map<String, String>> myJobs =
sampleJobs.map((j) => Map<String, String>.from(j)).toList();

// Titles of the tasks this worker already sent an offer for.
final Set<String> appliedTasks = {};

final List<Map<String, String>> earnings = <Map<String, String>>[
  {
    'title': 'Restaurant Poster',
    'date': '12 Oct 2026',
    'amount': '2,000',
    'status': 'Paid',
  },
  {
    'title': 'Install Windows',
    'date': '8 Oct 2026',
    'amount': '1,500',
    'status': 'Paid',
  },
  {
    'title': 'Assignment Typing',
    'date': '2 Oct 2026',
    'amount': '800',
    'status': 'Paid',
  },
  {
    'title': 'Logo Redesign for Bakery',
    'date': 'In progress',
    'amount': '2,500',
    'status': 'Pending',
  },
  {
    'title': 'Fix Printer Setup',
    'date': 'In progress',
    'amount': '1,000',
    'status': 'Pending',
  },
];