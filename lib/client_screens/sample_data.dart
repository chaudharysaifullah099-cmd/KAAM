import '../auth/session.dart';

// Sample data used until Firebase is connected.

String get currentName =>
    UserSession.name.isEmpty ? 'Abdullah' : UserSession.name;

String get currentInitials =>
    UserSession.name.isEmpty ? 'AB' : UserSession.initials;

String initialsOf(String name) {
  final parts =
  name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

String formatAmount(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (m) => ',',
  );
}

String workerKeyOf(Map<String, String> worker) {
  final id = (worker['id'] ?? worker['workerId'] ?? worker['uid'] ?? '').trim();
  if (id.isNotEmpty) return id;
  return (worker['name'] ?? '').trim().toLowerCase();
}

const sampleWorkers = <Map<String, String>>[
  {
    'initials': 'AA',
    'name': 'Ali Ahmed',
    'role': 'Graphic Designer',
    'category': 'Design',
    'score': '92',
    'tasks': '48',
    'city': 'Lahore',
    'rate': '1500',
    'experience': '4 years',
    'rating': '4.8',
    'reviewCount': '36',
    'portfolio': 'Cafe Brand Kit, Eid Sale Posters, Restaurant Menu Redesign',
    'bio':
    'Graphic designer with 4 years of experience in logos, menus and social media posts.',
    'skills': 'Logo Design, Menu Design, Posters',
  },
  {
    'initials': 'SM',
    'name': 'Sara Malik',
    'role': 'IT Support',
    'category': 'IT Support',
    'score': '89',
    'tasks': '31',
    'city': 'Sahiwal',
    'rate': '1200',
    'experience': '3 years',
    'rating': '4.7',
    'reviewCount': '24',
    'portfolio': 'Office Network Setup, Windows Repair Guide, Laptop Speed Optimization',
    'bio':
    'Helps with software installation, laptop setup and everyday troubleshooting.',
    'skills': 'Windows, Software Setup, Troubleshooting',
  },
  {
    'initials': 'HR',
    'name': 'Hamza Raza',
    'role': 'Content Writer',
    'category': 'Writing',
    'score': '86',
    'tasks': '27',
    'city': 'Lahore',
    'rate': '1000',
    'experience': '2.5 years',
    'rating': '4.6',
    'reviewCount': '19',
    'portfolio': 'Tech Blog Series, E-commerce Product Copy, University Research Formatting',
    'bio':
    'Writes blog posts, product descriptions and assignment reports in English and Urdu.',
    'skills': 'Blog Posts, Proofreading, Urdu Writing',
  },
  {
    'initials': 'NF',
    'name': 'Noor Fatima',
    'role': 'Math Tutor',
    'category': 'Tutoring',
    'score': '90',
    'tasks': '40',
    'city': 'Multan',
    'rate': '900',
    'experience': '5 years',
    'rating': '4.9',
    'reviewCount': '32',
    'portfolio': 'Matric Exam Prep Batch, FSc Calculus Notes, Weekly Practice Tests',
    'bio':
    'Tutor for matric and intermediate students. Clear explanations and regular practice.',
    'skills': 'Math, Physics, Exam Prep',
  },
  {
    'initials': 'BK',
    'name': 'Bilal Khan',
    'role': 'UI Designer',
    'category': 'Design',
    'score': '84',
    'tasks': '22',
    'city': 'Faisalabad',
    'rate': '1800',
    'experience': '2 years',
    'rating': '4.5',
    'reviewCount': '15',
    'portfolio': 'Delivery App UI, SaaS Landing Page, Design System in Figma',
    'bio': 'Designs clean app screens and landing pages.',
    'skills': 'UI Design, Figma, Landing Pages',
  },
  {
    'initials': 'AS',
    'name': 'Ayesha Siddiqui',
    'role': 'Web Developer',
    'category': 'IT Support',
    'score': '88',
    'tasks': '35',
    'city': 'Islamabad',
    'rate': '2200',
    'experience': '4 years',
    'rating': '4.8',
    'reviewCount': '28',
    'portfolio': 'Bakery WordPress Site, Booking Form Fixes, Mobile Speed Audit',
    'bio': 'Builds and fixes small websites for local businesses.',
    'skills': 'Web Design, Bug Fixing, WordPress',
  },
];

const sampleTasks = <Map<String, String>>[
  {
    'title': 'Restaurant Menu Design',
    'status': 'Open',
    'info': 'Rs. 4,000 · 4 offers',
    'action': 'View Offers',
  },
  {
    'title': 'Laptop Software Installation',
    'status': 'In Progress',
    'info': 'Rs. 1,500',
    'action': 'Open Chat',
    'worker': 'Sara Malik',
  },
  {
    'title': 'Assignment Formatting',
    'status': 'Completed',
    'info': 'Rs. 800',
    'action': 'Leave Review',
    'worker': 'Hamza Raza',
  },
  {
    'title': 'Math Tutoring Sessions',
    'status': 'Open',
    'info': 'Rs. 2,500 · 2 offers',
    'action': 'View Offers',
  },
  {
    'title': 'Poster for College Event',
    'status': 'Open',
    'info': 'Rs. 1,200 · 3 offers',
    'action': 'View Offers',
  },
  {
    'title': 'Website Bug Fixes',
    'status': 'In Progress',
    'info': 'Rs. 3,000',
    'action': 'Open Chat',
    'worker': 'Ayesha Siddiqui',
  },
  {
    'title': 'Logo Redesign',
    'status': 'Completed',
    'info': 'Rs. 2,000',
    'action': 'Leave Review',
    'worker': 'Ali Ahmed',
  },
];

// Live copies loaded from Firestore. Sample values are used as the offline
// fallback until the database is available.
final List<Map<String, String>> myTasks =
    List<Map<String, String>>.from(sampleTasks);

final List<Map<String, String>> workerList =
    List<Map<String, String>>.from(sampleWorkers);