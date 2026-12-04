import 'package:flutter/material.dart';
void main() {
  runApp(const UniSphereApp());
}

const navy = Color(0xFF172554);
const blue = Color(0xFF356AE6);

class UniSphereApp extends StatelessWidget {
  const UniSphereApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniSphere',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(seedColor: blue),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String role = 'Student';
  String page = 'AI Assistant';

  final messageController = TextEditingController();

  final pages = [
    'AI Assistant',
    'Attendance',
    'Timetable',
    'Announcements',
    'Profile',
    'Settings',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              const ListTile(
                leading: Icon(Icons.school, color: blue, size: 30),
                title: Text(
                  'UniSphere',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('New Chat'),
                onTap: () {
                  setState(() => page = 'AI Assistant');
                  Navigator.pop(context);
                },
              ),
              const Divider(),
              Expanded(
                child: ListView(
                  children: pages.map((item) {
                    return ListTile(
                      leading: Icon(iconFor(item)),
                      title: Text(item),
                      selected: page == item,
                      onTap: () {
                        setState(() => page = item);
                        Navigator.pop(context);
                      },
                    );
                  }).toList(),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.person),
                title: Text('$role Account'),
              ),
            ],
          ),
        ),
      ),

      appBar: AppBar(
        title: const Text(
          'UniSphere',
          style: TextStyle(
            color: navy,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          DropdownButton<String>(
            value: role,
            underline: const SizedBox(),
            items: ['Student', 'Teacher', 'Admin'].map((item) {
              return DropdownMenuItem(
                value: item,
                child: Text(item),
              );
            }).toList(),
            onChanged: (value) {
              setState(() => role = value!);
            },
          ),
          const SizedBox(width: 12),
        ],
      ),

      body: page == 'AI Assistant'
          ? aiScreen()
          : serviceScreen(),
    );
  }

  Widget aiScreen() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.school, size: 55, color: blue),
              const SizedBox(height: 20),
              const Text(
                'How can I help you today?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  color: navy,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Your university, one conversation away.',
                style: TextStyle(color: Colors.blueGrey),
              ),
              const SizedBox(height: 30),

              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  prompt('Check my attendance'),
                  prompt('Show my timetable'),
                  prompt('Pending assignments'),
                  prompt('University announcements'),
                ],
              ),

              const SizedBox(height: 35),

              TextField(
                controller: messageController,
                decoration: InputDecoration(
                  hintText: 'Message UniSphere...',
                  prefixIcon: const Icon(Icons.chat_outlined),
                  suffixIcon: const Icon(Icons.arrow_upward),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'AI assistant integration will be added later.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget prompt(String text) {
    return ActionChip(
      label: Text(text),
      onPressed: () {
        messageController.text = text;
      },
    );
  }

  Widget serviceScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(iconFor(page), size: 55, color: blue),
            const SizedBox(height: 20),
            Text(
              page,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: navy,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Welcome to the $page section.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'This section will be connected to the backend.',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  IconData iconFor(String item) {
    switch (item) {
      case 'AI Assistant':
        return Icons.auto_awesome;
      case 'Attendance':
        return Icons.fact_check_outlined;
      case 'Timetable':
        return Icons.calendar_month;
      case 'Announcements':
        return Icons.campaign_outlined;
      case 'Profile':
        return Icons.person_outline;
      default:
        return Icons.settings_outlined;
    }
  }

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }
}
