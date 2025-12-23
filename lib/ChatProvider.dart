import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const BASE_HOST = "192.168.1.35:8080"; // use 10.0.2.2:8080 on Android emulator

class ChatProvider extends ChangeNotifier {
  // ------------------ USER STATE ------------------ //
  String? currentUser;
  String? avatarBase64Local;
  Map<String, String> userNames = {}; // userId → username

  // ------------------ CHAT STATE ------------------ //
  List<String> activeUsers = [];
  Map<String, List<Map<String, dynamic>>> chats = {};
  Map<String, int> unreadCounts = {};

  // ------------------ AVATAR CACHE ------------------ //
  Map<String, Uint8List?> avatarCacheBytes = {};

  // ------------------ WEBSOCKETS ------------------ //
  WebSocketChannel? chatChannel;
  WebSocketChannel? profileChannel;

  final ImagePicker _picker = ImagePicker();

  String? openChatUser; // For read ticks


  // ================================================================
  // INIT: Load my avatar from SharedPreferences on app start
  // ================================================================
  ChatProvider() {
    _loadAvatarFromLocal();
  }

  void _loadAvatarFromLocal() async {
    final prefs = await SharedPreferences.getInstance();
    avatarBase64Local = prefs.getString('myAvatar');
    notifyListeners();
  }


  // ================================================================
  // CONNECT BOTH SOCKETS
  // ================================================================
  void connect(String userId) {
    currentUser = userId;

    // ---------------- CHAT SOCKET ---------------- //
    final chatUri = Uri.parse('ws://$BASE_HOST/ws?userId=$userId');
    chatChannel = WebSocketChannel.connect(chatUri);

    chatChannel!.stream.listen((raw) {
      _handleChatSocketMessage(raw);
    }, onError: (e) {
      debugPrint("Chat WS Error $e");
    }, onDone: () {
      debugPrint("Chat WS Closed");
    });

    // ---------------- PROFILE SOCKET ---------------- //
    final profileUri = Uri.parse('ws://$BASE_HOST/ws/profile?userId=$userId');
    profileChannel = WebSocketChannel.connect(profileUri);

    profileChannel!.stream.listen((raw) {
      _handleProfileSocketMessage(raw);
    }, onError: (e) {
      debugPrint("Profile WS Error $e");
    }, onDone: () {
      debugPrint("Profile WS Closed");
    });
  }


  // ================================================================
  // HANDLE CHAT SOCKET EVENTS
  // ================================================================
  void _handleChatSocketMessage(dynamic raw) {
    try {
      final data = jsonDecode(raw.toString());
      final type = data['type'];

      if (type == 'activeUsers') {
        final users = List<String>.from(data['users'] ?? []);
        activeUsers = users.where((u) => u != currentUser).toList();
        notifyListeners();
        return;
      }

      if (type == 'message') {
        final sender = (data['senderId'] ?? '').toString();
        final receiver = (data['receiverId'] ?? '').toString();
        final msg = (data['message'] ?? '').toString();
        final msgType = (data['messageType'] ?? 'text').toString();

        final other = sender == currentUser ? receiver : sender;

        chats.putIfAbsent(other, () => []);
        chats[other]!.add({
          'sender': sender,
          'message': msg,
          'messageType': msgType,
          'timestamp': data['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
        });

        if (sender != currentUser) {
          unreadCounts[other] = (unreadCounts[other] ?? 0) + 1;
        }

        notifyListeners();
      }

    } catch (e) {
      debugPrint("Chat WS Parse Error: $e");
    }
  }


  // ================================================================
  // HANDLE PROFILE SOCKET EVENTS (REALTIME PROFILE SYNC)
  // ================================================================
  void _handleProfileSocketMessage(dynamic raw) async {
    try {
      final data = jsonDecode(raw.toString());
      if (data['type'] != 'profileUpdate') return;

      final userId = data['userId'];
      final username = data['username'];
      final avatarUrl = data['avatarUrl'];

      // ---------------- Update username ---------------- //
      if (username != null) {
        userNames[userId] = username;

        if (userId == currentUser) {
          currentUser = username;

          // save new username to SharedPreferences
          final prefs = await SharedPreferences.getInstance();
          prefs.setString('savedUser', username);
        }
      }

      // ---------------- Update avatar ---------------- //
      if (avatarUrl != null) {
        final fullUrl = "http://$BASE_HOST$avatarUrl";
        final res = await http.get(Uri.parse(fullUrl));

        if (res.statusCode == 200) {
          avatarCacheBytes[userId] = res.bodyBytes;

          // If MY PROFILE updated
          if (userId == currentUser) {
            final b64 = base64Encode(res.bodyBytes);
            avatarBase64Local = "data:image/jpeg;base64,$b64";

            final prefs = await SharedPreferences.getInstance();
            prefs.setString('myAvatar', avatarBase64Local!);
          }
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint("Profile WS Parse Error: $e");
    }
  }



  // ================================================================
  // SEND TEXT MESSAGE
  // ================================================================
  void sendMessageText(String receiver, String text) {
    if (chatChannel == null || currentUser == null) return;

    final payload = {
      'type': 'message',
      'senderId': currentUser,
      'receiverId': receiver,
      'message': text,
      'messageType': 'text',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    chatChannel!.sink.add(jsonEncode(payload));
  }


  // ================================================================
  // SEND IMAGE MESSAGE
  // ================================================================
  Future<void> sendImageFile(String receiver, XFile file) async {
    if (chatChannel == null || currentUser == null) return;

    final bytes = await file.readAsBytes();
    final b64 = base64Encode(bytes);

    final payload = {
      'type': 'message',
      'senderId': currentUser,
      'receiverId': receiver,
      'message': b64,
      'messageType': 'image',
      'timestamp': DateTime.now().millisecondsSinceEpoch
    };

    chatChannel!.sink.add(jsonEncode(payload));
  }

  Future<void> pickAndSendImage(String receiver, ImageSource src) async {
    final file = await _picker.pickImage(source: src, imageQuality: 70);
    if (file == null) return;
    await sendImageFile(receiver, file);
  }


  // ================================================================
  // AVATAR FETCHING / CACHING
  // ================================================================
  Future<Uint8List?> fetchAvatarBytes(String userId) async {
    final uri = Uri.parse('http://$BASE_HOST/users/$userId/avatar');
    try {
      final res = await http.get(uri);
      if (res.statusCode == 200) return res.bodyBytes;
    } catch (e) {
      debugPrint("Avatar fetch error: $e");
    }
    return null;
  }

  Future<Uint8List?> getAvatarBytes(String userId) async {
    if (avatarCacheBytes.containsKey(userId)) {
      return avatarCacheBytes[userId];
    }

    final bytes = await fetchAvatarBytes(userId);
    avatarCacheBytes[userId] = bytes;
    notifyListeners();
    return bytes;
  }


  // ================================================================
  // LOAD CHAT HISTORY
  // ================================================================
  Future<void> loadHistory(String other) async {
    if (currentUser == null) return;

    final uri = Uri.parse('http://$BASE_HOST/history?u1=$currentUser&u2=$other');

    try {
      final res = await http.get(uri);
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body);
        chats[other] = (list as List).map((e) {
          return {
            'sender': e['senderId'].toString(),
            'message': e['message'].toString(),
            'messageType': e['messageType'] ?? 'text',
            'timestamp': e['timestamp'] ?? DateTime.now().millisecondsSinceEpoch,
          };
        }).toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint("Load history error: $e");
    }
  }


  // ================================================================
  // REGISTER
  // ================================================================
  Future<void> registerWithAvatar(String id, String? avatarBase64) async {
    final uri = Uri.parse('http://$BASE_HOST/users/register');
    final body = {'id': id, 'username': id};

    if (avatarBase64 != null) body['avatarBase64'] = avatarBase64;

    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );

    if (res.statusCode == 200 || res.statusCode == 201) {
      avatarBase64Local = avatarBase64;

      final prefs = await SharedPreferences.getInstance();
      prefs.setString('myAvatar', avatarBase64Local ?? "");
    }
  }


  // ================================================================
  // UPDATE USERNAME
  // ================================================================
  Future<bool> updateUsername(String newName) async {
    if (currentUser == null) return false;

    final uri = Uri.parse('http://$BASE_HOST/users/profile'); // FIXED

    try {
      final body = {
        "id": currentUser,          // old userId
        "username": newName,        // new username
        "avatarBase64": null        // unchanged (your backend allows this)
      };

      final res = await http.put(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (res.statusCode == 200) {
        // Update locally
        final prefs = await SharedPreferences.getInstance();
        prefs.setString('savedUser', newName);

        currentUser = newName;
        userNames[newName] = newName;

        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint("Username update error: $e");
    }

    return false;
  }

}
