import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get currentUserId => _auth.currentUser!.uid;

  String getChatRoomId(String uid1, String uid2) {
    List<String> ids = [uid1, uid2];
    ids.sort();
    return ids.join("_");
  }

  Future<String> createOrGetChatRoom({required String otherUserId}) async {
    String roomId = getChatRoomId(currentUserId, otherUserId);

    DocumentReference roomRef = _firestore.collection('chatrooms').doc(roomId);
    DocumentSnapshot roomSnap = await roomRef.get();

    if (!roomSnap.exists) {
      await roomRef.set({
        'participants': [currentUserId, otherUserId],
        'lastMessage': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    return roomId;
  }

  Future<void> sendMessage({
    required String roomId,
    required String text,
  }) async {
    if (text.trim().isEmpty) return;

    final roomRef = _firestore.collection('chatrooms').doc(roomId);
    final messagesRef = roomRef.collection('messages');

    await messagesRef.add({
      'senderId': currentUserId,
      'text': text.trim(),
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
    });

    await roomRef.set({
      'participants': roomId.split('_'),
      'lastMessage': text.trim(),
      'lastMessageTime': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Stream<QuerySnapshot> getMessages(String roomId) {
    return _firestore
        .collection('chatrooms')
        .doc(roomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }
}
