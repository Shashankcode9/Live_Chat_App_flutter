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

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();
  TextEditingController nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final chat = context.read<ChatProvider>();
    nameCtrl.text = chat.currentUser ?? "";
  }


  Future<void> _changeAvatar() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (file == null) return;

    final bytes = await file.readAsBytes();
    String b64 = base64Encode(bytes);
    String dataUri = "data:image/jpeg;base64,$b64";

    final chat = context.read<ChatProvider>();

    // Update server (re-register with same username)
    await chat.registerWithAvatar(chat.currentUser!, dataUri);

    // Update local storage
    final prefs = await SharedPreferences.getInstance();
    prefs.setString('myAvatar', dataUri);

    // Update provider
    chat.avatarBase64Local = dataUri;
    chat.notifyListeners();
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    String? myAvatar = chat.avatarBase64Local;
    ImageProvider? avatarImage;

    if (myAvatar != null) {
      if (myAvatar.startsWith("data:")) {
        myAvatar = myAvatar.split(",")[1];
      }
      avatarImage = MemoryImage(base64Decode(myAvatar));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Profile"),
        backgroundColor: const Color(0xFF075E54),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            GestureDetector(
              onTap: _changeAvatar,
              child: CircleAvatar(
                radius: 70,
                backgroundColor: Colors.grey[300],
                backgroundImage: avatarImage,
                child: avatarImage == null
                    ? const Icon(Icons.camera_alt, size: 40, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 20),

            // Username field
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: "Username",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),

            const SizedBox(height: 15),

            // Save button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF128C7E),
                  foregroundColor: Colors.white),
              onPressed: () async {
                String newName = nameCtrl.text.trim();
                if (newName.isEmpty) return;

                final chat = context.read<ChatProvider>();

                bool ok = await chat.updateUsername(newName);
                if (ok && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Username updated"),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
              child: const Text("Save"),
            ),
          ],
        ),

      ),
    );
  }
}
