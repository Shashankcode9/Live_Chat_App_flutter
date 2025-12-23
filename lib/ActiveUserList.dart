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

import 'ChatScreen.dart';
import 'ProfileScreen.dart';


const BASE_HOST = "192.168.1.35:8080"; // use 10.0.2.2:8080 on Android emulator

class ActiveUsersScreen extends StatelessWidget {
  const ActiveUsersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Consumer<ChatProvider>(builder: (context, chat, _) {
      final users = chat.activeUsers;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF075E54),
          title: Row(children: [
            FutureBuilder<String?>(
              future: Future.value(chat.avatarBase64Local),
              builder: (context, snap) {
                ImageProvider? img;
                if (snap.hasData && snap.data != null) {
                  String b64 = snap.data!;
                  if (b64.startsWith("data:")) b64 = b64.split(",")[1];
                  img = MemoryImage(base64Decode(b64));
                }
                return CircleAvatar(
                  backgroundColor: Colors.white24,
                  backgroundImage: img,
                  child: img == null
                      ? Text(chat.currentUser![0].toUpperCase(), style: const TextStyle(color: Colors.white))
                      : null,
                );
              },
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chat.currentUser ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                const Text("My Profile", style: TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
          ]),
          actions: [
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
              },
            ),
          ],
        ),

        body: users.isEmpty
            ? Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/empty_chat.png', height: 140, width: 140, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            const SizedBox(height: 8),
            const Text('No active users', style: TextStyle(fontSize: 16))
          ]),
        )
            : ListView.builder(
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            final unread = chat.unreadCounts[user] ?? 0;
            return ListTile(
              leading: FutureBuilder<Uint8List?>(
                future: chat.getAvatarBytes(user),
                builder: (context, snap) {
                  if (snap.hasData && snap.data != null) {
                    return CircleAvatar(
                      backgroundImage: MemoryImage(snap.data!),
                    );
                  }
                  return CircleAvatar(
                    backgroundColor: const Color(0xFF128C7E),
                    foregroundColor: Colors.white,
                    child: Text(user[0].toUpperCase()),
                  );
                },
              ),
              title: Text(user, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(chat.activeUsers.contains(user) ? 'Online' : 'Offline', style: const TextStyle(fontSize: 12)),
              trailing: unread > 0
                  ? Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(color: Color(0xFF25D366), shape: BoxShape.circle),
                child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 12)),
              )
                  : null,
              onTap: () async {
                await chat.loadHistory(user);
                chat.unreadCounts[user] = 0;
                chat.notifyListeners();
                Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(otherUser: user)));
              },
            );
          },
        ),
      );
    });
  }
}

