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


const BASE_HOST = "192.168.1.35:8080"; // use 10.0.2.2:8080 on Android emulator

class ChatScreen extends StatefulWidget {
  final String otherUser;
  const ChatScreen({super.key, required this.otherUser});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController msgCtrl = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(scrollController.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _pickAndSendImage() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (file == null) return;
    await context.read<ChatProvider>().sendImageFile(widget.otherUser, file);
  }

  @override
  void initState() {
    super.initState();
    // clear unread
    final chat = context.read<ChatProvider>();
    chat.unreadCounts[widget.otherUser] = 0;
    // mark this chat as open for read ticks
    chat.openChatUser = widget.otherUser;
    chat.notifyListeners();
  }

  @override
  void dispose() {
    final chat = context.read<ChatProvider>();
    if (chat.openChatUser == widget.otherUser) {
      chat.openChatUser = null;
      chat.notifyListeners();
    }
    super.dispose();
  }

  Widget _buildTickIcon(ChatProvider chat, String other) {
    // Single grey tick (sent) -> Single grey
    // Double grey tick (delivered) -> when other is in activeUsers
    // Double blue tick (read) -> when other is currently viewing this chat (openChatUser==other)
    final isOtherActive = chat.activeUsers.contains(other);
    final isOtherReading = chat.openChatUser == other;
    if (isOtherReading) {
      // double blue
      return Row(mainAxisSize: MainAxisSize.min, children: const [
        Icon(Icons.done_all, size: 16, color: Color(0xFF34B7F1)),
      ]);
    } else if (isOtherActive) {
      // double grey
      return Row(mainAxisSize: MainAxisSize.min, children: const [
        Icon(Icons.done_all, size: 16, color: Colors.grey),
      ]);
    } else {
      // single grey
      return Row(mainAxisSize: MainAxisSize.min, children: const [
        Icon(Icons.check, size: 16, color: Colors.grey),
      ]);
    }
  }

  Widget _buildMessageBubble(BuildContext context, Map<String, dynamic> m, ChatProvider chat) {
    final sender = m['sender'] ?? '';
    final type = (m['messageType'] ?? 'text');
    final isMe = sender == chat.currentUser;
    final raw = m['message'] ?? '';
    final timestamp = m['timestamp'] ?? 0;

    if (type == 'image') {
      // decode base64 with optional data: prefix
      String b64 = raw as String;
      if (b64.startsWith('data:')) {
        final comma = b64.indexOf(',');
        if (comma >= 0) b64 = b64.substring(comma + 1);
      }
      Uint8List bytes;
      try {
        bytes = base64Decode(b64);
      } catch (e) {
        bytes = Uint8List(0);
      }
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 4, offset: const Offset(0, 2))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: bytes.isNotEmpty
                ? Image.memory(bytes, width: MediaQuery.of(context).size.width * 0.63, height: 180, fit: BoxFit.cover)
                : Container(
              width: MediaQuery.of(context).size.width * 0.63,
              height: 140,
              color: Colors.grey[200],
              child: const Center(child: Icon(Icons.broken_image, size: 40)),
            ),
          ),
        ),
      );
    } else {
      // text bubble
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            decoration: BoxDecoration(
              color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(12),
                topRight: const Radius.circular(12),
                bottomLeft: isMe ? const Radius.circular(12) : const Radius.circular(3),
                bottomRight: isMe ? const Radius.circular(3) : const Radius.circular(12),
              ),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 2, offset: const Offset(0, 1))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(raw, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 6),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_formatTime(timestamp), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(width: 6),
                  if (isMe) _buildTickIcon(chat, widget.otherUser),
                ]),
              ],
            ),
          ),
        ),
      );
    }
  }

  static String _formatTime(dynamic ts) {
    try {
      final millis = (ts is int) ? ts : int.parse(ts.toString());
      final dt = DateTime.fromMillisecondsSinceEpoch(millis);
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    } catch (e) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ChatProvider>(builder: (context, chat, _) {
      final messages = chat.chats[widget.otherUser] ?? [];
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

      final otherIsOnline = chat.activeUsers.contains(widget.otherUser);
      final otherIsReading = chat.openChatUser == widget.otherUser;

      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF075E54),
          titleSpacing: 0,
          title: Row(children: [
            // IconButton(
            //     onPressed: () => Navigator.of(context).pop(),
            //     icon: const Icon(Icons.arrow_back_ios, size: 20, color: Colors.white)),
            FutureBuilder<Uint8List?>(
              future: chat.getAvatarBytes(widget.otherUser),
              builder: (context, snap) {
                if (snap.hasData && snap.data != null) {
                  return CircleAvatar(
                    backgroundImage: MemoryImage(snap.data!),
                  );
                }
                return CircleAvatar(
                  backgroundColor: Colors.white24,
                  child: Text(widget.otherUser[0].toUpperCase()),
                );
              },
            ),

            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.otherUser, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
                const SizedBox(height: 2),
                Text(otherIsReading ? 'Online ' : (otherIsOnline ? 'Online' : 'Last seen recently'), style: const TextStyle(fontSize: 12, color: Colors.white70)),
              ]),
            ),
            IconButton(onPressed: () {}, icon: const Icon(Icons.video_call, color: Colors.white)),
            IconButton(onPressed: () {}, icon: const Icon(Icons.call, color: Colors.white)),
            const SizedBox(width: 6),
          ]),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[i];
                  return _buildMessageBubble(context, m, chat);
                },
              ),
            ),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.emoji_emotions_outlined, color: Colors.grey), onPressed: () {}),
                IconButton(icon: const Icon(Icons.attach_file, color: Colors.grey), onPressed: () => _showImageOptions(context)),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(24)),
                    child: TextField(
                      controller: msgCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Message', border: InputBorder.none),
                      minLines: 1,
                      maxLines: 5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    final text = msgCtrl.text.trim();
                    if (text.isEmpty) return;
                    context.read<ChatProvider>().sendMessageText(widget.otherUser, text);
                    msgCtrl.clear();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF25D366)),
                    child: const Icon(Icons.send, color: Colors.white, size: 20),
                  ),
                )
              ]),
            )
          ],
        ),
      );
    });
  }

  void _showImageOptions(BuildContext context) {
    showModalBottomSheet(
        context: context,
        builder: (_) {
          return SafeArea(
            child: Wrap(children: [
              ListTile(leading: const Icon(Icons.photo_library), title: const Text('Photo & Video Library'), onTap: () async {
                Navigator.of(context).pop();
                final XFile? file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                if (file == null) return;
                await context.read<ChatProvider>().sendImageFile(widget.otherUser, file);
              }),
              ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Camera'), onTap: () async {
                Navigator.of(context).pop();
                final XFile? file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 70);
                if (file == null) return;
                await context.read<ChatProvider>().sendImageFile(widget.otherUser, file);
              }),
            ]),
          );
        });
  }
}
