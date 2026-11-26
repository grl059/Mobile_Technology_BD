import 'package:flutter/material.dart';
import 'db_helper.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    await DbHelper.insertUser({
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'password': _password.text,
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Амжилттай бүртгэгдлээ')),
    );
    _formKey.currentState!.reset();
    _name.clear();
    _email.clear();
    _password.clear();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Бүртгэл'),
        actions: [
          IconButton(
            icon: const Icon(Icons.list),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const UsersPage())),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Нэр'),
                validator: (v) => v!.trim().isEmpty ? 'Нэр оруулна уу' : null,
              ),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Имэйл'),
                validator: (v) => !v!.contains('@') ? 'Имэйл буруу' : null,
              ),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Нууц үг'),
                validator: (v) =>
                    v!.length < 6 ? 'Хамгийн багадаа 6 тэмдэгт' : null,
              ),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: _save, child: const Text('Бүртгүүлэх')),
            ],
          ),
        ),
      ),
    );
  }
}

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  late Future<List<Map<String, dynamic>>> _users = DbHelper.getUsers();

  void _reload() => setState(() => _users = DbHelper.getUsers());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Бүртгэлтэй хэрэглэгчид')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _users,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data!;
          if (items.isEmpty) return const Center(child: Text('Хоосон байна'));
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (_, i) => ListTile(
              title: Text(items[i]['name']),
              subtitle:
                  Text('${items[i]['email']}  ${items[i]['phone'] ?? ''}'),
              trailing: IconButton(
                icon: const Icon(Icons.delete),
                onPressed: () async {
                  await DbHelper.deleteUser(items[i]['id']);
                  _reload();
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
