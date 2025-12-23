import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:chat_app_frontend/ChatProvider.dart';
import 'package:chat_app_frontend/RegisterScreen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'AutoLoginScreen.dart';


const BASE_HOST = "192.168.1.35:8080"; // use 10.0.2.2:8080 on Android emulator

class ChatApp extends StatelessWidget {
  final String? savedUser;
  const ChatApp({super.key, this.savedUser});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ChatProvider(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _buildWhatsAppTheme(),
        home: savedUser == null
            ? const RegisterScreen()
            : AutoLoginScreen(username: savedUser!), // <-- auto login
      ),
    );
  }

  ThemeData _buildWhatsAppTheme() {
    return ThemeData(
      fontFamily: 'Roboto',
      primaryColor: const Color(0xFF128C7E),
      scaffoldBackgroundColor: const Color(0xFFF0F2F5),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF075E54),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Color(0xFF25D366),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: InputBorder.none,
      ),
    );
  }
}
