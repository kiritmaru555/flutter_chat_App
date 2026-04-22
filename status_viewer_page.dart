import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

class StatusViewerPage extends StatefulWidget {
  final String userId;

  const StatusViewerPage({super.key, required this.userId});

  @override
  State<StatusViewerPage> createState() => _StatusViewerPageState();
}

class _StatusViewerPageState extends State<StatusViewerPage> {
  int currentIndex = 0;

  late final Timestamp now;

  final currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    now = Timestamp.now();
  }

  // ✅ DELETE FUNCTION (FIXED)
  Future<void> deleteStatus(String statusId) async {
    try {
      print("Deleting status ID: $statusId"); // debug

      await FirebaseFirestore.instance
          .collection('statuses')
          .doc(statusId)
          .delete();

      if (!mounted) return;

      Navigator.pop(context); // close viewer

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Status deleted successfully")),
      );
    } catch (e) {
      print("Delete error: $e");

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Failed to delete status")));
    }
  }

  // ✅ CONFIRM DELETE POPUP
  Future<void> confirmDelete(String statusId) async {
    final confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black,
        title: const Text(
          "Delete Status",
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          "Do you want to delete this status?",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await deleteStatus(statusId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('statuses')
            .where('userId', isEqualTo: widget.userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                "No status found",
                style: TextStyle(color: Colors.white),
              ),
            );
          }

          final docs = snapshot.data!.docs;

          if (currentIndex >= docs.length) {
            currentIndex = 0;
          }

          final doc = docs[currentIndex];
          final data = doc.data() as Map<String, dynamic>;

          final mediaUrl = (data['mediaUrl'] ?? '').toString();
          final userName = (data['userName'] ?? 'User').toString();
          final type = (data['type'] ?? 'image').toString();
          final text = (data['text'] ?? '').toString();

          final isMyStatus = currentUser?.uid == widget.userId;

          return Stack(
            children: [
              // 👇 1. TAP AREA (BOTTOM - BACKGROUND)
              Positioned.fill(
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          if (currentIndex > 0) {
                            setState(() {
                              currentIndex--;
                            });
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          if (currentIndex < docs.length - 1) {
                            setState(() {
                              currentIndex++;
                            });
                          } else {
                            Navigator.pop(context);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // 👇 2. IMAGE / CONTENT
              Positioned.fill(
                child: IgnorePointer(
                  child: type == 'image' && mediaUrl.isNotEmpty
                      ? Image.network(mediaUrl, fit: BoxFit.contain)
                      : Center(
                          child: Text(
                            text.isNotEmpty ? text : "No Media",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                ),
              ),

              // 👇 3. TEXT OVERLAY
              if (text.isNotEmpty && mediaUrl.isNotEmpty)
                Positioned(
                  bottom: 40,
                  left: 20,
                  right: 20,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      text,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),

              // 👇 4. TOP BAR (TOP MOST - CLICKABLE)
              Positioned(
                top: 45,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          userName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),

                    // ✅ DELETE BUTTON
                    if (isMyStatus)
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () async {
                          print("DELETE CLICKED"); // 🔍 DEBUG

                          final confirm = await showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              backgroundColor: Colors.black,
                              title: const Text(
                                "Delete Status",
                                style: TextStyle(color: Colors.white),
                              ),
                              content: const Text(
                                "Do you want to delete this status?",
                                style: TextStyle(color: Colors.white70),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text("Cancel"),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text(
                                    "Delete",
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (confirm == true) {
                            await deleteStatus(doc.id);
                          }
                        },
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
