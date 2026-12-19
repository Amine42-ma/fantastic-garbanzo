import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const int kTarget = 12; // عدد المختبرين المطلوب
const int kDays = 14; // عدد الأيام المطلوبة

void main() => runApp(const TesterApp());

String _today() {
  final n = DateTime.now();
  final m = n.month.toString().padLeft(2, '0');
  final d = n.day.toString().padLeft(2, '0');
  return '${n.year}-$m-$d';
}

int daysSince(String? s) {
  if (s == null) return 0;
  final d = DateTime.tryParse(s);
  if (d == null) return 0;
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day)
      .difference(DateTime(d.year, d.month, d.day))
      .inDays;
}

class Account {
  String email;
  String? optIn; // تاريخ الاشتراك في الاختبار
  String? lastActive; // آخر يوم فُتح فيه التطبيق

  Account(this.email, {this.optIn, this.lastActive});

  Map<String, dynamic> toJson() => {'e': email, 'o': optIn, 'a': lastActive};

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        j['e'] as String,
        optIn: j['o'] as String?,
        lastActive: j['a'] as String?,
      );
}

class TesterApp extends StatelessWidget {
  const TesterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مدير المختبرين',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.teal,
        brightness: Brightness.dark,
      ),
      themeMode: ThemeMode.system,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Account> accounts = [];
  String link = '';
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('accounts');
    final list = <Account>[];
    if (raw != null) {
      for (final e in jsonDecode(raw) as List) {
        list.add(Account.fromJson(Map<String, dynamic>.from(e as Map)));
      }
    }
    if (!mounted) return;
    setState(() {
      accounts = list;
      link = p.getString('link') ?? '';
      loaded = true;
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'accounts',
      jsonEncode(accounts.map((a) => a.toJson()).toList()),
    );
    await p.setString('link', link);
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _copy(String text, String msg) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _snack(msg);
  }

  Future<void> _launch(String url) async {
    try {
      final ok =
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) _snack('تعذر فتح الرابط');
    } catch (_) {
      if (mounted) _snack('تعذر فتح الرابط');
    }
  }

  // يفتح رابط الاختبار مع اختيار الحساب المطلوب في متصفح الجوال
  Future<void> _openWithAccount(Account a) async {
    if (link.trim().isEmpty) {
      _snack('أضف رابط الاختبار أولًا');
      return;
    }
    final url = 'https://accounts.google.com/AccountChooser'
        '?Email=${Uri.encodeComponent(a.email)}'
        '&continue=${Uri.encodeComponent(link.trim())}';
    await _launch(url);
  }

  Future<void> _addAccounts() async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _TextDialog(
        title: 'إضافة حسابات',
        hint: 'ألصق الإيميلات (واحد في كل سطر أو بفاصلة)',
        type: TextInputType.multiline,
      ),
    );
    if (text == null || text.isEmpty) return;
    final existing = accounts.map((a) => a.email.toLowerCase()).toSet();
    var added = 0;
    for (final e in text.split(RegExp(r'[\s,;]+'))) {
      final m = e.trim();
      if (m.contains('@') && existing.add(m.toLowerCase())) {
        accounts.add(Account(m));
        added++;
      }
    }
    setState(() {});
    await _save();
    if (!mounted) return;
    _snack('تمت إضافة $added حساب');
  }

  Future<void> _editLink() async {
    final v = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: 'رابط الاختبار',
        hint: 'https://play.google.com/apps/testing/...',
        initial: link,
        type: TextInputType.url,
      ),
    );
    if (v == null) return;
    setState(() => link = v);
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final today = _today();
    final opted = accounts.where((a) => a.optIn != null).length;
    final done = accounts
        .where((a) => a.optIn != null && daysSince(a.optIn) >= kDays)
        .length;
    final activeToday = accounts
        .where((a) => a.optIn != null && a.lastActive == today)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('مدير المختبرين'),
        actions: [
          IconButton(
            tooltip: 'نسخ كل الإيميلات',
            icon: const Icon(Icons.content_copy),
            onPressed: accounts.isEmpty
                ? null
                : () => _copy(
                      accounts.map((a) => a.email).join(','),
                      'تم نسخ ${accounts.length} إيميل (ألصقها في Play Console)',
                    ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addAccounts,
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة حسابات'),
      ),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                _summary(opted, done, activeToday),
                const SizedBox(height: 8),
                if (accounts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'لا توجد حسابات بعد.\nاضغط "إضافة حسابات" وألصق إيميلاتك.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                for (var i = 0; i < accounts.length; i++)
                  _accountCard(i, accounts[i]),
              ],
            ),
    );
  }

  Widget _summary(int opted, int done, int activeToday) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'المشتركون: $opted من $kTarget',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text('أكملوا $kDays يومًا: $done   •   فتحوا التطبيق اليوم: $activeToday'),
            const Divider(height: 20),
            Text(
              link.isEmpty ? 'لم تضف رابط الاختبار بعد' : link,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _editLink,
                  icon: const Icon(Icons.edit, size: 16),
                  label: const Text('الرابط'),
                ),
                if (link.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _copy(link, 'تم نسخ الرابط'),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('نسخ'),
                  ),
                if (link.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _launch(link),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('فتح'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountCard(int i, Account a) {
    final cs = Theme.of(context).colorScheme;
    final joined = a.optIn != null;
    final days = daysSince(a.optIn);
    final activeToday = a.lastActive == _today();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    a.email,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'reset') {
                      setState(() {
                        a.optIn = null;
                        a.lastActive = null;
                      });
                    } else {
                      setState(() => accounts.remove(a));
                    }
                    await _save();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'reset', child: Text('إعادة ضبط الحالة')),
                    PopupMenuItem(value: 'delete', child: Text('حذف')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (!joined)
              Text('لم يشترك في الاختبار بعد', style: TextStyle(color: cs.outline))
            else ...[
              Text(days >= kDays
                  ? '✅ أكمل $kDays يومًا'
                  : 'مضى $days من $kDays يومًا'),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: (days / kDays).clamp(0.0, 1.0).toDouble(),
              ),
              const SizedBox(height: 6),
              Text(
                activeToday ? '✅ فُتح التطبيق اليوم' : '⚠️ لم يُفتح التطبيق اليوم',
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _copy(a.email, 'تم نسخ الإيميل'),
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('نسخ الإيميل'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _openWithAccount(a),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('فتح الرابط بهذا الحساب'),
                ),
                if (!joined)
                  FilledButton.icon(
                    onPressed: () {
                      setState(() {
                        a.optIn = _today();
                        a.lastActive = _today();
                      });
                      _save();
                    },
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('تم الاشتراك'),
                  ),
                if (joined && !activeToday)
                  FilledButton.icon(
                    onPressed: () {
                      setState(() => a.lastActive = _today());
                      _save();
                    },
                    icon: const Icon(Icons.touch_app, size: 16),
                    label: const Text('فتحت التطبيق اليوم'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String initial;
  final TextInputType type;

  const _TextDialog({
    required this.title,
    required this.hint,
    this.initial = '',
    this.type = TextInputType.text,
  });

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final TextEditingController c =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: widget.type,
        maxLines: widget.type == TextInputType.multiline ? 6 : 1,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text.trim()),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
