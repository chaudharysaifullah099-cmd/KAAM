import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../authentication_screen/create_account_screen.dart';
import '../authentication_screen/login_screen.dart';
import '../dev/firebase_collection_init_screen.dart';
import '../widgets/widgets.dart';

class GetStartedScreen extends StatefulWidget {
  const GetStartedScreen({super.key});

  @override
  State<GetStartedScreen> createState() => _GetStartedScreenState();
}

class _GetStartedScreenState extends State<GetStartedScreen> {
  int _tab = 0;
  DateTime _now = DateTime.now();

  static const _tabs = ['Home', 'About', 'Services', 'Contact'];
  static const _services = <Map<String, String>>[
    {'title': 'Website Development', 'desc': 'Professional websites for businesses and individuals.', 'icon': 'web'},
    {'title': 'Mobile App Development', 'desc': 'Android and iOS apps built for real users.', 'icon': 'mobile'},
    {'title': 'Graphic Designing', 'desc': 'Logos, posters, menus and brand visuals.', 'icon': 'design'},
    {'title': 'UI/UX Designing', 'desc': 'Clean, user-friendly interfaces and experiences.', 'icon': 'ux'},
    {'title': 'Home Cleaning', 'desc': 'Reliable home cleaning and maintenance help.', 'icon': 'clean'},
    {'title': 'Digital Marketing', 'desc': 'Grow your reach with smart digital campaigns.', 'icon': 'marketing'},
  ];

  void _refreshTime() {
    setState(() => _now = DateTime.now());
  }

  String _formatDate(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    const days = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    final day = days[d.weekday - 1];
    final month = months[d.month - 1];
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    final second = d.second.toString().padLeft(2, '0');
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '$day, ${d.day} $month ${d.year}  $hour:$minute:$second $ampm';
  }

  IconData _iconFor(String key) {
    switch (key) {
      case 'web': return Icons.language;
      case 'mobile': return Icons.phone_iphone;
      case 'design': return Icons.palette_outlined;
      case 'ux': return Icons.dashboard_customize_outlined;
      case 'clean': return Icons.cleaning_services_outlined;
      case 'marketing': return Icons.campaign_outlined;
      default: return Icons.work_outline;
    }
  }

  void _openLogin() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  void _openSignup() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateAccountScreen()));
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onLongPress: kDebugMode
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const FirebaseCollectionInitScreen()),
                            );
                          }
                        : null,
                    child: const KaamLogo(size: 36),
                  ),
                  const SizedBox(width: 10),
                  Text('KAAM', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kDark)),
                  const Spacer(),
                  TextButton(onPressed: _openLogin, child: const Text('Log in', style: TextStyle(color: kGreen, fontWeight: FontWeight.w600))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_tabs.length, (i) {
                    final selected = _tab == i;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(_tabs[i]),
                        selected: selected,
                        onSelected: (_) => setState(() => _tab = i),
                        selectedColor: kLightGreen,
                        labelStyle: TextStyle(color: selected ? kGreen : kDark, fontWeight: FontWeight.w600, fontSize: 12),
                        side: BorderSide(color: selected ? kGreen : kBorder),
                        backgroundColor: kCard,
                      ),
                    );
                  }),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: _buildTab(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTab() {
    switch (_tab) {
      case 1: return _about();
      case 2: return _servicesTab();
      case 3: return _contact();
      default: return _home();
    }
  }

  Widget _home() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Find Work. Get Things Done.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, height: 1.2)),
              const SizedBox(height: 10),
              const Text('KAAM connects clients with skilled workers for digital and home services — nearby or remote.', style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.5)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  const Icon(Icons.access_time, size: 16, color: Color(0xFF2EC48A)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_formatDate(_now), style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500))),
                  InkWell(onTap: _refreshTime, child: const Icon(Icons.refresh, size: 16, color: Colors.white70)),
                ]),
              ),
              const SizedBox(height: 16),
              PrimaryButton(text: 'Get Started', onPressed: _openSignup),
              const SizedBox(height: 10),
              OutlineGreenButton(text: 'I Already Have an Account', onPressed: _openLogin),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _openSignup,
                  child: const Text('Join as Worker', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('Our Services', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 4),
        Text('Everything you need, in one place.', style: TextStyle(fontSize: 12, color: kGrey)),
        const SizedBox(height: 12),
        _servicesGrid(),
        const SizedBox(height: 20),
        _ctaCard(),
      ],
    );
  }

  Widget _about() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('About KAAM', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 10),
        Text(
          'KAAM is a platform that connects people who need work done with skilled workers who can do it. '
          'From digital services like web development and design to everyday home services, KAAM makes it simple to post a task, receive offers, and get the job done with trust.',
          style: TextStyle(fontSize: 13, color: kGrey, height: 1.6),
        ),
        const SizedBox(height: 16),
        _infoTile(Icons.verified_outlined, 'Trusted work', 'Clear task details, offers, and reviews help you choose with confidence.'),
        _infoTile(Icons.bolt_outlined, 'Fast & simple', 'Post a task in minutes and connect with the right person quickly.'),
        _infoTile(Icons.handshake_outlined, 'For clients & workers', 'One platform where clients find help and workers find real opportunities.'),
        const SizedBox(height: 16),
        _ctaCard(),
      ],
    );
  }

  Widget _servicesTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Services', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 6),
        Text('Choose from our most popular categories.', style: TextStyle(fontSize: 13, color: kGrey)),
        const SizedBox(height: 14),
        _servicesGrid(),
        const SizedBox(height: 20),
        _ctaCard(),
      ],
    );
  }

  Widget _contact() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Contact Us', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 6),
        Text('We\'re here to help. Reach out anytime.', style: TextStyle(fontSize: 13, color: kGrey)),
        const SizedBox(height: 16),
        _infoTile(Icons.email_outlined, 'Email', 'support@kaam.app'),
        _infoTile(Icons.phone_outlined, 'Phone', '+92 300 0000000'),
        _infoTile(Icons.location_on_outlined, 'Location', 'Pakistan'),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorder)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ready to start?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
            const SizedBox(height: 6),
            Text('Create an account or log in to post tasks and find work.', style: TextStyle(fontSize: 12, color: kGrey)),
            const SizedBox(height: 12),
            PrimaryButton(text: 'Create Account', onPressed: _openSignup),
            const SizedBox(height: 8),
            OutlineGreenButton(text: 'Log In', onPressed: _openLogin),
          ]),
        ),
      ],
    );
  }

  Widget _servicesGrid() {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth > 420;
      final width = wide ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: _services.map((s) {
          return SizedBox(
            width: width,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kBorder),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(10)),
                  child: Icon(_iconFor(s['icon'] ?? ''), color: kGreen, size: 20),
                ),
                const SizedBox(height: 10),
                Text(s['title'] ?? '', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kDark)),
                const SizedBox(height: 4),
                Text(s['desc'] ?? '', style: TextStyle(fontSize: 11, color: kGrey, height: 1.4)),
              ]),
            ),
          );
        }).toList(),
      );
    });
  }

  Widget _infoTile(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kBorder), color: kCard),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: kGreen, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kDark)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 12, color: kGrey, height: 1.4)),
        ])),
      ]),
    );
  }

  Widget _ctaCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kLightGreen, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Start with KAAM today', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kDark)),
        const SizedBox(height: 6),
        Text('Post a task as a client or find work as a skilled worker.', style: TextStyle(fontSize: 12, color: kGrey)),
        const SizedBox(height: 12),
        PrimaryButton(text: 'Create Account', onPressed: _openSignup),
        const SizedBox(height: 8),
        OutlineGreenButton(text: 'Log In', onPressed: _openLogin),
      ]),
    );
  }
}
