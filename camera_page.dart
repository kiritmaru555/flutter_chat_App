import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'Buttom_menu_bar.dart';
import 'Homepage.dart' as home;
import 'Buttom_menu_bar.dart';

class CameraPage extends StatelessWidget {
  const CameraPage({super.key});

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;

    return WillPopScope(
      // ✅ HANDLE DEVICE BACK BUTTON
      onWillPop: () async {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const home.HomePage()),
        );
        return false; // ❌ prevent app close
      },

      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},

            child: Column(
              children: [
                const SizedBox(height: 20),

                // 🔝 HEADER
                Row(
                  children: [
                    IconButton(
                      // ✅ FIXED BACK BUTTON
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const home.HomePage(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    const Text(
                      "Requests",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),

                // 📩 REQUEST LIST
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('chat_requests')
                        .where('receiverId', isEqualTo: currentUserId)
                        .where('status', isEqualTo: 'pending')
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final requests = snapshot.data!.docs;

                      if (requests.isEmpty) {
                        return const Center(
                          child: Text(
                            "No requests",
                            style: TextStyle(color: Colors.white70),
                          ),
                        );
                      }

                      return ListView.builder(
                        itemCount: requests.length,
                        itemBuilder: (context, index) {
                          final doc = requests[index];
                          final data = doc.data() as Map<String, dynamic>;

                          final senderId = data['senderId'];

                          return FutureBuilder<DocumentSnapshot>(
                            future: FirebaseFirestore.instance
                                .collection('users')
                                .doc(senderId)
                                .get(),
                            builder: (context, userSnapshot) {
                              if (!userSnapshot.hasData) {
                                return const SizedBox();
                              }

                              final userData =
                                  userSnapshot.data!.data()
                                      as Map<String, dynamic>;

                              final name = userData['name'] ?? 'User';
                              final image = userData['image'] ?? '';

                              return Card(
                                color: Colors.white10,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundImage: image.isNotEmpty
                                        ? NetworkImage(image)
                                        : null,
                                    child: image.isEmpty
                                        ? const Icon(Icons.person)
                                        : null,
                                  ),
                                  title: Text(
                                    name,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  subtitle: const Text(
                                    "Wants to chat with you",
                                    style: TextStyle(color: Colors.white70),
                                  ),

                                  // 🔥 ACTION BUTTONS
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // ❌ REJECT
                                      IconButton(
                                        icon: const Icon(
                                          Icons.close,
                                          color: Colors.red,
                                        ),
                                        onPressed: () async {
                                          await FirebaseFirestore.instance
                                              .collection('chat_requests')
                                              .doc(doc.id)
                                              .update({'status': 'rejected'});

                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text("Request rejected"),
                                            ),
                                          );
                                        },
                                      ),

                                      // ✅ ACCEPT
                                      IconButton(
                                        icon: const Icon(
                                          Icons.check,
                                          color: Colors.green,
                                        ),
                                        onPressed: () async {
                                          final chatId = getChatId(
                                            currentUserId,
                                            senderId,
                                          );

                                          // add to allowed chats
                                          await FirebaseFirestore.instance
                                              .collection('allowed_chats')
                                              .doc(chatId)
                                              .set({
                                                'users': [
                                                  currentUserId,
                                                  senderId,
                                                ],
                                              });

                                          // update request
                                          await FirebaseFirestore.instance
                                              .collection('chat_requests')
                                              .doc(doc.id)
                                              .update({'status': 'accepted'});

                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text("Request accepted"),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),

                // 🔻 BOTTOM NAV
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: BottomMenuBar(currentIndex: 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// 🔑 CHAT ID FUNCTION
String getChatId(String uid1, String uid2) {
  return uid1.hashCode <= uid2.hashCode ? "${uid1}_$uid2" : "${uid2}_$uid1";
}
