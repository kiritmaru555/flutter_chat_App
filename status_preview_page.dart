import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class StatusPreviewPage extends StatefulWidget {
  final File file;

  const StatusPreviewPage({super.key, required this.file});

  @override
  State<StatusPreviewPage> createState() => _StatusPreviewPageState();
}

class _StatusPreviewPageState extends State<StatusPreviewPage> {
  bool isUploading = false;

  /// 🔥 CHANGE THIS
  final String cloudName = "dvwmwidog";
  final String uploadPreset = "chat_upload";

  Future<void> uploadStatus() async {
    try {
      setState(() => isUploading = true);

      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception("User not logged in");
      }

      final currentUid = currentUser.uid;

      /// 🔥 CLOUDINARY UPLOAD
      final uri = Uri.parse(
        "https://api.cloudinary.com/v1_1/$cloudName/image/upload",
      );

      final request = http.MultipartRequest("POST", uri);

      request.fields['upload_preset'] = uploadPreset;
      request.files.add(
        await http.MultipartFile.fromPath('file', widget.file.path),
      );

      final response = await request.send();

      final res = await http.Response.fromStream(response);

      if (response.statusCode != 200) {
        throw Exception("Upload failed: ${res.body}");
      }

      final data = jsonDecode(res.body);
      final imageUrl = data['secure_url'];

      /// 🔥 GET USER DATA
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .get();

      final userData = userDoc.data() ?? {};

      /// 🔥 SAVE STATUS
      await FirebaseFirestore.instance.collection('statuses').add({
        'userId': currentUid,
        'userName': userData['name'] ?? 'User',
        'userImage': userData['image'] ?? '',
        'mediaUrl': imageUrl,
        'type': 'image',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(hours: 24)),
        ),
      });

      if (!mounted) return;

      Navigator.pop(context, true);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Status uploaded")));
    } catch (e) {
      setState(() => isUploading = false);

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Preview"),
        backgroundColor: Colors.black,
      ),
      body: Stack(
        children: [
          Center(child: Image.file(widget.file)),

          if (isUploading) const Center(child: CircularProgressIndicator()),

          Positioned(
            bottom: 20,
            right: 20,
            child: FloatingActionButton(
              backgroundColor: Colors.green,
              onPressed: uploadStatus,
              child: const Icon(Icons.send),
            ),
          ),
        ],
      ),
    );
  }
}
