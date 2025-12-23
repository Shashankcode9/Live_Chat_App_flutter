import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:chat_app_frontend/ChatProvider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ActiveUserList.dart';


const BASE_HOST = "192.168.1.35:8080"; // use 10.0.2.2:8080 on Android emulator

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController userCtrl = TextEditingController();
  String? avatarBase64;
  XFile? picked;
  final ImagePicker _picker = ImagePicker();
  bool loading = false;

  Future<void> pickAvatar() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      picked = file;
      avatarBase64 = 'data:image/jpeg;base64,' + base64Encode(bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(children: [
          GestureDetector(
            onTap: pickAvatar,
            child: FutureBuilder<String?>(
              future: Future.value(
                  picked != null ? null : context.watch<ChatProvider>().avatarBase64Local),
              builder: (context, snap) {
                ImageProvider? img;

                if (picked != null) {
                  img = FileImage(File(picked!.path));
                } else if (snap.hasData && snap.data != null) {
                  String b64 = snap.data!;
                  if (b64.startsWith('data:')) {
                    final comma = b64.indexOf(',');
                    b64 = b64.substring(comma + 1);
                  }
                  img = MemoryImage(base64Decode(b64));
                }

                return CircleAvatar(
                  radius: 52,
                  backgroundColor: const Color(0xFF075E54),
                  backgroundImage: img,
                  child: img == null
                      ? const Icon(Icons.camera_alt, size: 34, color: Colors.white)
                      : null,
                );
              },
            ),
          ),

          const SizedBox(height: 14),
          TextField(
            controller: userCtrl,
            decoration: InputDecoration(
              labelText: 'Username',
              labelStyle: TextStyle(color: Colors.grey[700]),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF128C7E), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
            onPressed: loading
                ? null
                : () async {
              final id = userCtrl.text.trim();
              if (id.isEmpty) return;
              setState(() => loading = true);
              await context.read<ChatProvider>().registerWithAvatar(id, avatarBase64);
              SharedPreferences prefs = await SharedPreferences.getInstance();
              prefs.setString('savedUser', id);

              context.read<ChatProvider>().connect(id);
              setState(() => loading = false);
              if (!mounted) return;
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ActiveUsersScreen()));
            },
            child: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Continue'),
          )
        ]),
      ),
    );
  }
}
