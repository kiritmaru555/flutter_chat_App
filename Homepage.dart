import 'dart:io';
import 'dart:ui';
import 'status_preview_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'status_viewer_page.dart';

import 'Login.dart';
import 'calls_page.dart';
import 'camera_page.dart';
import 'chat_page.dart';
import 'profile.dart';
import 'settings_page.dart';

const Color accentColor = Color(0xFF59D6E8);
const Color textColor = Colors.white;
const Color subTextColor = Color(0xCCFFFFFF);
const Color borderColor = Color(0x33FFFFFF);

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final TextEditingController searchController = TextEditingController();
  String searchText = "";
  final String currentUid = FirebaseAuth.instance.currentUser!.uid;

  String _getRoomId(String uid1, String uid2) {
    final ids = [uid1, uid2];
    ids.sort();
    return ids.join('_');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    saveFcmToken();
    setOnline(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setOnline(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      setOnline(false);
    }
  }
  Future<void> setOnline(bool status) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(currentUid).set({
        'isOnline': status,
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> saveFcmToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      await FirebaseFirestore.instance.collection('users').doc(currentUid).set({
        'fcmToken': token,
      }, SetOptions(merge: true));

      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUid)
            .set({'fcmToken': newToken}, SetOptions(merge: true));
      });
    } catch (_) {}
  }

  void showLogoutDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.grey.shade900,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
          title: const Text("Logout", style: TextStyle(color: Colors.white)),
          content: const Text(
            "Are you sure you want to logout?",
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                "Cancel",
                style: TextStyle(color: Colors.white),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await logoutUser(context);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text(
                "Logout",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget buildAvatar({
    required String name,
    required String imageUrl,
    double radius = 24,
  }) {
    if (imageUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(imageUrl),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.white.withOpacity(0.18),
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : "U",
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.75,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Future<void> logoutUser(BuildContext context) async {
    try {
      await setOnline(false);
      await FirebaseAuth.instance.signOut();

      if (!context.mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Logout failed: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0F2027),
                    Color(0xFF203A43),
                    Color(0xFF2C5364),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  HeaderSection(
                    currentUid: currentUid,
                    buildAvatar: buildAvatar,
                    onLogoutTap: showLogoutDialog,
                  ),
                  const SizedBox(height: 16),
                  StatusSection(
                    buildAvatar: buildAvatar,
                    currentUid: currentUid,
                  ),
                  const SizedBox(height: 16),
                  SearchBarWidget(
                    controller: searchController,
                    onChanged: (value) {
                      setState(() {
                        searchText = value.trim();
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('chatrooms')
                          .where('participants', arrayContains: currentUid)
                          .orderBy('lastMessageTime', descending: true)
                          .snapshots(),
                      builder: (context, chatSnapshot) {
                        if (chatSnapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: accentColor,
                            ),
                          );
                        }

                        if (chatSnapshot.hasError) {
                          return Center(
                            child: Text(
                              "Something went wrong\n${chatSnapshot.error}",
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                          );
                        }

                        final roomDocs = chatSnapshot.data?.docs ?? [];
                        final query = searchText.toLowerCase();

                        if (searchText.isEmpty && roomDocs.isNotEmpty) {
                          return FutureBuilder<List<Map<String, dynamic>>>(
                            future: _buildFilteredChatList(roomDocs, query),
                            builder: (context, filteredSnapshot) {
                              if (filteredSnapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Center(
                                  child: CircularProgressIndicator(
                                    color: accentColor,
                                  ),
                                );
                              }

                              final filteredChats = filteredSnapshot.data ?? [];

                              if (filteredChats.isEmpty) {
                                return glassContainer(
                                  borderRadius: 22,
                                  child: const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(20),
                                      child: Text(
                                        "No chats yet",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return ListView.separated(
                                itemCount: filteredChats.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final chat = filteredChats[index];
                                  final otherUserUid =
                                      chat['otherUserUid'] as String;
                                  final name = chat['name'] as String;
                                  final image = chat['image'] as String;
                                  final lastMessage =
                                      chat['lastMessage'] as String;
                                  final unreadCount =
                                      chat['unreadCount'] as int;
                                  final timeText = chat['timeText'] as String;

                                  return AnimatedChatTile(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => ChatPage(
                                            chatroomId: _getRoomId(
                                              currentUid,
                                              otherUserUid,
                                            ),
                                            otherUserId: otherUserUid,
                                            otherUserName: name,
                                            otherUserImage: image,
                                          ),
                                        ),
                                      );
                                    },
                                    child: glassContainer(
                                      borderRadius: 22,
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          OnlineAvatar(
                                            userId: otherUserUid,
                                            name: name,
                                            imageUrl: image,
                                            buildAvatar: buildAvatar,
                                            radius: 28,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  name,
                                                  style: const TextStyle(
                                                    color: textColor,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  lastMessage.isNotEmpty
                                                      ? lastMessage
                                                      : "Tap to start chat",
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: subTextColor,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                timeText,
                                                style: const TextStyle(
                                                  color: subTextColor,
                                                  fontSize: 11,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              if (unreadCount > 0)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          20,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    unreadCount.toString(),
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        }

                        return StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('users')
                              .snapshots(),
                          builder: (context, userSnapshot) {
                            if (userSnapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: accentColor,
                                ),
                              );
                            }

                            if (userSnapshot.hasError) {
                              return Center(
                                child: Text(
                                  "Error loading users\n${userSnapshot.error}",
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              );
                            }

                            final allUsers = userSnapshot.data?.docs ?? [];

                            final users = allUsers.where((doc) {
                              final data = doc.data() as Map<String, dynamic>;
                              final uid = (data['uid'] ?? '').toString();
                              final name = (data['name'] ?? '')
                                  .toString()
                                  .toLowerCase();

                              return uid.isNotEmpty &&
                                  uid != currentUid &&
                                  (query.isEmpty || name.contains(query));
                            }).toList();

                            if (users.isEmpty) {
                              return glassContainer(
                                borderRadius: 22,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Text(
                                      searchText.isEmpty
                                          ? "No users found"
                                          : "No matching users found",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }

                            return ListView.separated(
                              itemCount: users.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final userData =
                                    users[index].data() as Map<String, dynamic>;
                                final otherUserUid = (userData['uid'] ?? '')
                                    .toString();
                                final name =
                                    (userData['name'] ?? 'Unknown User')
                                        .toString();
                                final image = (userData['image'] ?? '')
                                    .toString();

                                return InkWell(
                                  onTap: () {
                                    handleUserTap(
                                      context: context,
                                      currentUid: currentUid,
                                      otherUserUid: otherUserUid,
                                      userName: name,
                                      imageUrl: image,
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(22),
                                  child: glassContainer(
                                    borderRadius: 22,
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        OnlineAvatar(
                                          userId: otherUserUid,
                                          name: name,
                                          imageUrl: image,
                                          buildAvatar: buildAvatar,
                                          radius: 28,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: const TextStyle(
                                                  color: textColor,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              const Text(
                                                "Tap to start chat",
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: subTextColor,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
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
                  const SizedBox(height: 12),
                  const BottomMenuBar(currentIndex: 0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // handle user tap to start chat or open existing chat
  Future<void> handleUserTap({
    required BuildContext context,
    required String currentUid,
    required String otherUserUid,
    required String userName,
    required String imageUrl,
  }) async {
    final ids = [currentUid, otherUserUid]..sort();
    final chatId = ids.join('_');

    final allowedDoc = await FirebaseFirestore.instance
        .collection('allowed_chats')
        .doc(chatId)
        .get();

    if (allowedDoc.exists) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatroomId: chatId,
            otherUserId: otherUserUid,
            otherUserName: userName,
            otherUserImage: imageUrl,
          ),
        ),
      );
      return;
    }

    final existingRequest = await FirebaseFirestore.instance
        .collection('chat_requests')
        .where('senderId', isEqualTo: currentUid)
        .where('receiverId', isEqualTo: otherUserUid)
        .where('status', isEqualTo: 'pending')
        .get();

    if (existingRequest.docs.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Request already sent")));
      return;
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Send chat request?"),
        content: const Text("This user must accept before you can chat."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('chat_requests').add({
                'senderId': currentUid,
                'receiverId': otherUserUid,
                'status': 'pending',
                'createdAt': FieldValue.serverTimestamp(),
              });

              if (context.mounted) Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Chat request sent")),
              );
            },
            child: const Text("Send"),
          ),
        ],
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _buildFilteredChatList(
    List<QueryDocumentSnapshot> roomDocs,
    String query,
  ) async {
    final List<Map<String, dynamic>> filteredChats = [];

    for (final roomDoc in roomDocs) {
      final roomData = roomDoc.data() as Map<String, dynamic>;
      final participants = List<String>.from(roomData['participants'] ?? []);

      if (participants.length < 2) continue;

      final otherUserUid = participants.firstWhere(
        (id) => id != currentUid,
        orElse: () => '',
      );

      if (otherUserUid.isEmpty) continue;

      final userSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(otherUserUid)
          .get();

      if (!userSnapshot.exists) continue;

      final userData = userSnapshot.data() as Map<String, dynamic>;
      final name = (userData['name'] ?? 'Unknown User').toString();
      final image = (userData['image'] ?? '').toString();
      final lastMessage = (roomData['lastMessage'] ?? '').toString();
      final unreadCount = (roomData['unreadCount_$currentUid'] ?? 0) as int;

      final nameLower = name.toLowerCase();
      final messageLower = lastMessage.toLowerCase();

      if (query.isNotEmpty &&
          !nameLower.contains(query) &&
          !messageLower.contains(query)) {
        continue;
      }

      String timeText = "";
      final ts = roomData['lastMessageTime'];
      if (ts is Timestamp) {
        final dt = ts.toDate();
        final hour = dt.hour == 0
            ? 12
            : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'pm' : 'am';
        timeText = "$hour:$minute $ampm";
      }

      filteredChats.add({
        'otherUserUid': otherUserUid,
        'name': name,
        'image': image,
        'lastMessage': lastMessage,
        'unreadCount': unreadCount,
        'timeText': timeText,
      });
    }

    return filteredChats;
  }
}

class HeaderSection extends StatelessWidget {
  final String currentUid;
  final Widget Function({
    required String name,
    required String imageUrl,
    double radius,
  })
  buildAvatar;
  final VoidCallback onLogoutTap;

  const HeaderSection({
    super.key,
    required this.currentUid,
    required this.buildAvatar,
    required this.onLogoutTap,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .snapshots(),
      builder: (context, snapshot) {
        String name = "User";
        String imageUrl = "";

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          name = (data['name'] ?? 'User').toString();
          imageUrl = (data['image'] ?? '').toString();
        }

        return glassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          borderRadius: 24,
          child: Row(
            children: [
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfilePage()),
                  );
                },
                child: buildAvatar(name: name, imageUrl: imageUrl, radius: 34),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Welcome",
                      style: TextStyle(color: subTextColor, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: textColor,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onLogoutTap,
                child: glassIconButton(Icons.logout),
              ),
            ],
          ),
        );
      },
    );
  }
}

class SearchBarWidget extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const SearchBarWidget({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return glassContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      borderRadius: 22,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(color: textColor),
        decoration: const InputDecoration(
          border: InputBorder.none,
          hintText: "Search chats",
          hintStyle: TextStyle(color: subTextColor),
          prefixIcon: Icon(Icons.search, color: Colors.white),
        ),
      ),
    );
  }
}

class BottomMenuBar extends StatelessWidget {
  final int currentIndex;

  const BottomMenuBar({super.key, required this.currentIndex});

  void _navigate(BuildContext context, int index) {
    if (index == currentIndex) return;

    Widget page;

    switch (index) {
      case 0:
        page = const HomePage();
        break;
      case 1:
        page = const CallsPage();
        break;
      case 2:
        page = const CameraPage();
        break;
      case 3:
        page = const SettingsPage();
        break;
      default:
        page = const HomePage();
    }

    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return glassContainer(
      borderRadius: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          BottomBarIcon(
            icon: Icons.chat_bubble,
            active: currentIndex == 0,
            onTap: () => _navigate(context, 0),
          ),
          BottomBarIcon(
            icon: Icons.call,
            active: currentIndex == 1,
            onTap: () => _navigate(context, 1),
          ),
          BottomBarIcon(
            icon: Icons.mail,
            active: currentIndex == 2,
            onTap: () => _navigate(context, 2),
          ),
          BottomBarIcon(
            icon: Icons.settings,
            active: currentIndex == 3,
            onTap: () => _navigate(context, 3),
          ),
        ],
      ),
    );
  }
}

class BottomBarIcon extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const BottomBarIcon({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: active
              ? accentColor.withOpacity(0.28)
              : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.18)),
        ),
        child: AnimatedScale(
          duration: const Duration(milliseconds: 200),
          scale: active ? 1.1 : 1.0,
          child: Icon(icon, color: active ? accentColor : Colors.white),
        ),
      ),
    );
  }
}

class OnlineAvatar extends StatelessWidget {
  final String userId;
  final String name;
  final String imageUrl;
  final double radius;
  final Widget Function({
    required String name,
    required String imageUrl,
    double radius,
  })
  buildAvatar;

  const OnlineAvatar({
    super.key,
    required this.userId,
    required this.name,
    required this.imageUrl,
    required this.buildAvatar,
    this.radius = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        buildAvatar(name: name, imageUrl: imageUrl, radius: radius),
        Positioned(
          bottom: 2,
          right: 2,
          child: StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData || !snapshot.data!.exists) {
                return const SizedBox();
              }

              final data = snapshot.data!.data() as Map<String, dynamic>;
              final isOnline = data['isOnline'] ?? false;

              return Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: isOnline ? Colors.green : Colors.grey,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black, width: 1.4),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class StatusSection extends StatelessWidget {
  final String currentUid;
  final Widget Function({
    required String name,
    required String imageUrl,
    double radius,
  })
  buildAvatar;

  const StatusSection({
    super.key,
    required this.buildAvatar,
    required this.currentUid,
  });

  @override
  Widget build(BuildContext context) {

    return SizedBox(
      height: 105,
      child: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('statuses').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const SizedBox();
          }

          final now = DateTime.now();
          final docs = snapshot.data!.docs;
          final Map<String, Map<String, dynamic>> grouped = {};

          for (final doc in docs) {
            final data = doc.data() as Map<String, dynamic>;

            final expiresAt = data['expiresAt'];
            if (expiresAt is Timestamp) {
              if (expiresAt.toDate().isBefore(now)) continue;
            } else {
              continue;
            }

            final uid = (data['userId'] ?? '').toString();
            if (uid.isEmpty) continue;

            if (!grouped.containsKey(uid)) {
              grouped[uid] = data;
            }
          }

          final statusList = grouped.values.toList();

          return ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: statusList.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              if (index == 0) {
                return GestureDetector(
                  onTap: () async {
                    final picker = ImagePicker();

                    final XFile? file = await picker.pickImage(
                      source: ImageSource.gallery,
                    );

                    if (file == null) return;

                    if (!context.mounted) return;

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            StatusPreviewPage(file: File(file.path)),
                      ),
                    );
                  },
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          StreamBuilder<DocumentSnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('users')
                                .doc(currentUid)
                                .snapshots(),
                            builder: (context, snapshot) {
                              String myName = "Me";
                              String myImage = "";

                              if (snapshot.hasData && snapshot.data!.exists) {
                                final data =
                                    snapshot.data!.data()
                                        as Map<String, dynamic>;
                                myName = (data['name'] ?? 'Me').toString();
                                myImage = (data['image'] ?? '').toString();
                              }

                              return buildAvatar(
                                name: myName,
                                imageUrl: myImage,
                                radius: 28,
                              );
                            },
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.add,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        "My Status",
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                );
              }

              final status = statusList[index - 1];
              final name = (status['userName'] ?? 'User').toString();
              final image = (status['userImage'] ?? '').toString();
              final userId = (status['userId'] ?? '').toString();

              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StatusViewerPage(userId: userId),
                    ),
                  );
                },
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Colors.greenAccent, Colors.blueAccent],
                        ),
                      ),
                      child: buildAvatar(
                        name: name,
                        imageUrl: image,
                        radius: 28,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 70,
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class ChatDetailPage extends StatefulWidget {
  final String currentUid;
  final String otherUserUid;
  final String userName;
  final String imageUrl;
  final Widget Function({
    required String name,
    required String imageUrl,
    double radius,
  })
  buildAvatar;

  const ChatDetailPage({
    super.key,
    required this.currentUid,
    required this.otherUserUid,
    required this.userName,
    required this.imageUrl,
    required this.buildAvatar,
  });

  @override
  State<ChatDetailPage> createState() => _ChatDetailPageState();
}

class _ChatDetailPageState extends State<ChatDetailPage> {
  final TextEditingController messageController = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  bool _isUploading = false;

  String get roomId {
    final ids = [widget.currentUid, widget.otherUserUid];
    ids.sort();
    return ids.join('_');
  }

  @override
  void initState() {
    super.initState();
    //now = Timestamp.now();
    createChatRoomIfNeeded();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await markMessagesAsSeen();
    });
  }
  // Accept request

  Future<void> acceptRequest(
    String requestId,
    String senderId,
    String receiverId,
  ) async {
    final ids = [senderId, receiverId]..sort();
    final chatId = ids.join('_');

    await FirebaseFirestore.instance
        .collection('chat_requests')
        .doc(requestId)
        .update({'status': 'accepted'});

    await FirebaseFirestore.instance
        .collection('allowed_chats')
        .doc(chatId)
        .set({
          'users': ids,
          'accepted': true,
          'createdAt': FieldValue.serverTimestamp(),
        });
  }
  // reject request

  Future<void> rejectRequest(String requestId) async {
    await FirebaseFirestore.instance
        .collection('chat_requests')
        .doc(requestId)
        .update({'status': 'rejected'});
  }

  // request permission for chat

  Future<void> handleUserTap({
    required BuildContext context,
    required String currentUid,
    required String otherUserUid,
    required String userName,
    required String imageUrl,
  }) async {
    final ids = [currentUid, otherUserUid]..sort();
    final chatId = ids.join('_');

    final allowedDoc = await FirebaseFirestore.instance
        .collection('allowed_chats')
        .doc(chatId)
        .get();

    if (allowedDoc.exists) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatroomId: chatId,
            otherUserId: otherUserUid,
            otherUserName: userName,
            otherUserImage: imageUrl,
          ),
        ),
      );
      return;
    }

    final existingRequest = await FirebaseFirestore.instance
        .collection('chat_requests')
        .where('senderId', isEqualTo: currentUid)
        .where('receiverId', isEqualTo: otherUserUid)
        .where('status', isEqualTo: 'pending')
        .get();

    if (existingRequest.docs.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Request already sent")));
      return;
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Send chat request?"),
        content: const Text("This user must accept before you can chat."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('chat_requests').add({
                'senderId': currentUid,
                'receiverId': otherUserUid,
                'status': 'pending',
                'createdAt': FieldValue.serverTimestamp(),
              });

              if (context.mounted) Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Chat request sent")),
              );
            },
            child: const Text("Send"),
          ),
        ],
      ),
    );
  }

  Future<void> createChatRoomIfNeeded() async {
    final roomRef = FirebaseFirestore.instance
        .collection('chatrooms')
        .doc(roomId);

    final roomSnap = await roomRef.get();

    if (!roomSnap.exists) {
      await roomRef.set({
        'participants': [widget.currentUid, widget.otherUserUid],
        'lastMessage': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'unreadCount_${widget.currentUid}': 0,
        'unreadCount_${widget.otherUserUid}': 0,
      });
    }
  }

  Future<void> markMessagesAsSeen() async {
    final roomRef = FirebaseFirestore.instance
        .collection('chatrooms')
        .doc(roomId);

    final unseenMessages = await roomRef
        .collection('messages')
        .where('senderId', isEqualTo: widget.otherUserUid)
        .where('seen', isEqualTo: false)
        .get();

    final batch = FirebaseFirestore.instance.batch();

    for (final doc in unseenMessages.docs) {
      batch.update(doc.reference, {'seen': true});
    }

    batch.set(roomRef, {
      'unreadCount_${widget.currentUid}': 0,
    }, SetOptions(merge: true));

    await batch.commit();
  }

  Future<void> sendMessage() async {
    final text = messageController.text.trim();
    if (text.isEmpty) return;

    final roomRef = FirebaseFirestore.instance
        .collection('chatrooms')
        .doc(roomId);

    await roomRef.collection('messages').add({
      'senderId': widget.currentUid,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
      'type': 'text',
      'fileUrl': '',
      'fileName': '',
    });

    await roomRef.set({
      'participants': [widget.currentUid, widget.otherUserUid],
      'lastMessage': text,
      'lastMessageTime': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'unreadCount_${widget.currentUid}': 0,
      'unreadCount_${widget.otherUserUid}': FieldValue.increment(1),
    }, SetOptions(merge: true));

    messageController.clear();
    setState(() {});

    await Future.delayed(const Duration(milliseconds: 150));
    if (scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<String?> uploadFileToFirebase(File file, String folderName) async {
    try {
      final fileName = DateTime.now().millisecondsSinceEpoch.toString();

      final ref = FirebaseStorage.instance
          .ref()
          .child('chat_uploads')
          .child(roomId)
          .child(folderName)
          .child(fileName);

      final taskSnapshot = await ref.putFile(file);
      final downloadUrl = await taskSnapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      debugPrint("Upload failed: $e");
      return null;
    }
  }

  Future<void> sendMediaMessage({
    required String type,
    required String fileUrl,
    required String fileName,
  }) async {
    final roomRef = FirebaseFirestore.instance
        .collection('chatrooms')
        .doc(roomId);

    await roomRef.collection('messages').add({
      'senderId': widget.currentUid,
      'text': '',
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
      'type': type,
      'fileUrl': fileUrl,
      'fileName': fileName,
    });

    await roomRef.set({
      'participants': [widget.currentUid, widget.otherUserUid],
      'lastMessage': type == 'image' ? '📷 Photo' : '📎 $fileName',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'unreadCount_${widget.currentUid}': 0,
      'unreadCount_${widget.otherUserUid}': FieldValue.increment(1),
    }, SetOptions(merge: true));

    await Future.delayed(const Duration(milliseconds: 150));
    if (scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void onEmojiTap() {
    messageController.text = "${messageController.text}🙂";
    messageController.selection = TextSelection.fromPosition(
      TextPosition(offset: messageController.text.length),
    );
    setState(() {});
  }

  Future<void> onAttachTap() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles();

      if (result == null || result.files.single.path == null) return;

      setState(() => _isUploading = true);

      final pickedFile = result.files.single;
      final file = File(pickedFile.path!);

      final fileUrl = await uploadFileToFirebase(file, 'files');

      if (fileUrl != null) {
        await sendMediaMessage(
          type: 'file',
          fileUrl: fileUrl,
          fileName: pickedFile.name,
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("File upload failed: $e")));
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> onCameraTap() async {
    try {
      final XFile? pickedImage = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
      );

      if (pickedImage == null) return;

      setState(() => _isUploading = true);

      final file = File(pickedImage.path);
      final imageUrl = await uploadFileToFirebase(file, 'images');

      if (imageUrl != null) {
        await sendMediaMessage(
          type: 'image',
          fileUrl: imageUrl,
          fileName: pickedImage.name,
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Camera upload failed: $e")));
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  @override
  void dispose() {
    messageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.network(
              "https://images.unsplash.com/photo-1519501025264-65ba15a82390?w=1200",
              fit: BoxFit.cover,
            ),
          ),
          Positioned.fill(
            child: Container(color: Colors.black.withOpacity(0.40)),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  ChatTopBar(
                    userName: widget.userName,
                    imageUrl: widget.imageUrl,
                    buildAvatar: widget.buildAvatar,
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('chatrooms')
                          .doc(roomId)
                          .collection('messages')
                          .orderBy('timestamp', descending: false)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: accentColor,
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Center(
                            child: Text(
                              "Error: ${snapshot.error}",
                              style: const TextStyle(color: Colors.white),
                            ),
                          );
                        }

                        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                          return const Center(
                            child: Text(
                              "Start your conversation",
                              style: TextStyle(color: subTextColor),
                            ),
                          );
                        }

                        final docs = snapshot.data!.docs;

                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (scrollController.hasClients) {
                            scrollController.jumpTo(
                              scrollController.position.maxScrollExtent,
                            );
                          }
                        });

                        return ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: docs.length,
                          itemBuilder: (context, index) {
                            final data =
                                docs[index].data() as Map<String, dynamic>;
                            final isMe =
                                (data['senderId'] ?? '') == widget.currentUid;
                            final message = (data['text'] ?? '').toString();
                            final type = (data['type'] ?? 'text').toString();
                            final fileUrl = (data['fileUrl'] ?? '').toString();
                            final fileName = (data['fileName'] ?? '')
                                .toString();

                            String time = "";
                            final ts = data['timestamp'];
                            if (ts is Timestamp) {
                              final dt = ts.toDate();
                              final hour = dt.hour == 0
                                  ? 12
                                  : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
                              final minute = dt.minute.toString().padLeft(
                                2,
                                '0',
                              );
                              final ampm = dt.hour >= 12 ? 'pm' : 'am';
                              time = "$hour:$minute $ampm";
                            }

                            return ChatBubble(
                              message: message,
                              isMe: isMe,
                              time: time,
                              type: type,
                              fileUrl: fileUrl,
                              fileName: fileName,
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_isUploading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(color: accentColor),
                    ),
                  MessageInputBar(
                    controller: messageController,
                    onEmojiTap: onEmojiTap,
                    onAttachTap: onAttachTap,
                    onCameraTap: onCameraTap,
                    onSendTap: sendMessage,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatTopBar extends StatelessWidget {
  final String userName;
  final String imageUrl;
  final Widget Function({
    required String name,
    required String imageUrl,
    double radius,
  })
  buildAvatar;

  const ChatTopBar({
    super.key,
    required this.userName,
    required this.imageUrl,
    required this.buildAvatar,
  });

  @override
  Widget build(BuildContext context) {
    return glassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: glassIconButton(Icons.arrow_back),
          ),
          const SizedBox(width: 12),
          buildAvatar(name: userName, imageUrl: imageUrl, radius: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userName,
                  style: const TextStyle(
                    color: textColor,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  "Online chat",
                  style: TextStyle(color: subTextColor, fontSize: 12),
                ),
              ],
            ),
          ),
          glassIconButton(Icons.call),
        ],
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  final String message;
  final bool isMe;
  final String time;
  final String type;
  final String fileUrl;
  final String fileName;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.time,
    required this.type,
    required this.fileUrl,
    required this.fileName,
  });

  Future<void> _openFile() async {
    if (fileUrl.isEmpty) return;
    final uri = Uri.parse(fileUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: const BoxConstraints(maxWidth: 270),
        child: glassContainer(
          borderRadius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          color: isMe
              ? accentColor.withOpacity(0.22)
              : Colors.white.withOpacity(0.10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Builder(
                  builder: (context) {
                    if (type == 'image' && fileUrl.isNotEmpty) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          fileUrl,
                          width: 200,
                          height: 220,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Text(
                              "Image not loading",
                              style: TextStyle(color: textColor),
                            );
                          },
                        ),
                      );
                    }

                    if (type == 'file' && fileUrl.isNotEmpty) {
                      return InkWell(
                        onTap: _openFile,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.insert_drive_file,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                fileName,
                                style: const TextStyle(
                                  color: textColor,
                                  fontSize: 14,
                                  decoration: TextDecoration.underline,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return Text(
                      message,
                      style: const TextStyle(color: textColor, fontSize: 14),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Text(
                time,
                style: const TextStyle(color: subTextColor, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MessageInputBar extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onEmojiTap;
  final Future<void> Function() onAttachTap;
  final Future<void> Function() onCameraTap;
  final Future<void> Function() onSendTap;

  const MessageInputBar({
    super.key,
    required this.controller,
    required this.onEmojiTap,
    required this.onAttachTap,
    required this.onCameraTap,
    required this.onSendTap,
  });

  @override
  State<MessageInputBar> createState() => _MessageInputBarState();
}

class _MessageInputBarState extends State<MessageInputBar> {
  bool get isTyping => widget.controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: glassContainer(
            borderRadius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: widget.onEmojiTap,
                  child: const Icon(
                    Icons.emoji_emotions_outlined,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    style: const TextStyle(color: textColor),
                    decoration: const InputDecoration(
                      hintText: "Type a message",
                      hintStyle: TextStyle(color: subTextColor),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => widget.onSendTap(),
                  ),
                ),
                GestureDetector(
                  onTap: widget.onAttachTap,
                  child: const Icon(Icons.attach_file, color: Colors.white),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: widget.onCameraTap,
                  child: const Icon(
                    Icons.camera_alt_outlined,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: isTyping ? widget.onSendTap : widget.onCameraTap,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.30),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withOpacity(0.20)),
            ),
            child: Icon(isTyping ? Icons.send : Icons.mic, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

Widget glassContainer({
  required Widget child,
  double borderRadius = 20,
  double blur = 14,
  EdgeInsets padding = const EdgeInsets.all(12),
  Color color = const Color(0x1AFFFFFF),
}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(borderRadius),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: borderColor, width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 18,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: child,
      ),
    ),
  );
}

Widget glassIconButton(IconData icon) {
  return Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.10),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withOpacity(0.18)),
    ),
    child: Icon(icon, color: Colors.white, size: 20),
  );
}

class AnimatedChatTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const AnimatedChatTile({super.key, required this.child, required this.onTap});

  @override
  State<AnimatedChatTile> createState() => _AnimatedChatTileState();
}

class _AnimatedChatTileState extends State<AnimatedChatTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () {
        setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
