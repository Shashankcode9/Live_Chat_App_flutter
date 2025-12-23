// lib/main.dart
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


class AutoLoginScreen extends StatefulWidget {
  final String username;
  const AutoLoginScreen({super.key, required this.username});

  @override
  State<AutoLoginScreen> createState() => _AutoLoginScreenState();
}

class _AutoLoginScreenState extends State<AutoLoginScreen> {
  @override
  void initState() {
    super.initState();
    final chat = context.read<ChatProvider>();
    chat.connect(widget.username);
    // chat.loadMyAvatar();
    Future.delayed(const Duration(milliseconds: 300), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ActiveUsersScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
