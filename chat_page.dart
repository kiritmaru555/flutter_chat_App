import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'user_profile_page.dart';

class ChatPage extends StatefulWidget {
  final String chatroomId;
  final String otherUserId;
  final String otherUserName;
  final String? otherUserImage;
  final String? otherUserEmail;

  const ChatPage({
    super.key,
    required this.chatroomId,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserImage,
    this.otherUserEmail,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _messageFocusNode = FocusNode();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ImagePicker _picker = ImagePicker();

  String? _recordedFilePath;
  bool _isPreviewMode = false;
  bool _isRecording = false;
  String? _currentlyPlayingUrl;

  String? replyingToMessage;
  String? replyingToSenderName;
  bool _showEmoji = false;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _markMessagesAsSeen();

    _messageFocusNode.addListener(() {
      if (_messageFocusNode.hasFocus && _showEmoji) {
        setState(() {
          _showEmoji = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _messageFocusNode.dispose();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  String get currentUid => _auth.currentUser!.uid;

  String _cloudinaryResourceTypeForMessageType(String type) {
    switch (type) {
      case 'image':
        return 'image';
      case 'video':
      case 'audio':
        return 'video';
      default:
        return 'raw';
    }
  }

  Future<String?> uploadToCloudinary(
    File file, {
    required String resourceType,
  }) async {
    try {
      final cloudName = "dvwmwidog";
      final preset = "chat_upload";

      final url = Uri.parse(
        "https://api.cloudinary.com/v1_1/$cloudName/$resourceType/upload",
      );

      final request = http.MultipartRequest('POST', url);
      request.fields['upload_preset'] = preset;
      request.files.add(await http.MultipartFile.fromPath('file', file.path));

      final response = await request.send();

      if (response.statusCode == 200) {
        final res = await http.Response.fromStream(response);
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        debugPrint("Cloudinary upload success: ${data['secure_url']}");
        return data['secure_url']?.toString();
      } else {
        final res = await http.Response.fromStream(response);
        debugPrint("Cloudinary upload failed: ${response.statusCode}");
        debugPrint("Cloudinary response: ${res.body}");
        return null;
      }
    } catch (e) {
      debugPrint("Upload error: $e");
      return null;
    }
  }

  Future<void> _downloadAndOpenFile(String url, String fileName) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safeName = fileName
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .replaceAll(' ', '_');
      final filePath = '${dir.path}/$safeName';

      await Dio().download(url, filePath);
      final result = await OpenFilex.open(filePath);

      if (!mounted) return;

      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Open failed: ${result.message}')),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Opened: $safeName')));
      }
    } catch (e) {
      debugPrint("Download/open error: $e");
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to open file: $e')));
    }
  }

  Future<void> _startRecording() async {
    if (await _audioRecorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(const RecordConfig(), path: path);

      setState(() {
        _isRecording = true;
      });
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _audioRecorder.stop();

      setState(() {
        _isRecording = false;
        _recordedFilePath = path;
        _isPreviewMode = path != null;
      });
    } catch (e) {
      debugPrint("Stop recording error: $e");
      setState(() {
        _isRecording = false;
        _recordedFilePath = null;
        _isPreviewMode = false;
      });
    }
  }

  Future<void> _playLocalAudio() async {
    if (_recordedFilePath == null) return;

    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(DeviceFileSource(_recordedFilePath!));
    } catch (e) {
      debugPrint("Local audio play error: $e");
    }
  }

  Future<void> _sendRecordedAudio() async {
    if (_recordedFilePath == null) return;

    final file = File(_recordedFilePath!);
    final audioUrl = await uploadToCloudinary(file, resourceType: 'video');
    if (audioUrl == null) return;

    final fileName = _recordedFilePath!.split('/').last;

    await _firestore
        .collection('chatrooms')
        .doc(widget.chatroomId)
        .collection('messages')
        .add({
          'senderId': currentUid,
          'type': 'audio',
          'text': '',
          'fileUrl': audioUrl,
          'fileName': fileName,
          'timestamp': FieldValue.serverTimestamp(),
          'seen': false,
          'replyText': replyingToMessage ?? '',
          'replySenderName': replyingToSenderName ?? '',
        });

    await _firestore.collection('chatrooms').doc(widget.chatroomId).set({
      'participants': [currentUid, widget.otherUserId],
      'lastMessage': '🎵 Audio',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'unreadCount_${widget.otherUserId}': FieldValue.increment(1),
      'unreadCount_$currentUid': 0,
    }, SetOptions(merge: true));

    setState(() {
      _recordedFilePath = null;
      _isPreviewMode = false;
      replyingToMessage = null;
      replyingToSenderName = null;
    });

    _scrollToBottom();
  }

  void _cancelRecording() {
    setState(() {
      _recordedFilePath = null;
      _isPreviewMode = false;
    });
  }

  Future<void> _togglePlayAudio(String url) async {
    if (_currentlyPlayingUrl == url) {
      await _audioPlayer.stop();
      setState(() => _currentlyPlayingUrl = null);
      return;
    }

    await _audioPlayer.stop();
    await _audioPlayer.play(UrlSource(url));

    setState(() => _currentlyPlayingUrl = url);

    _audioPlayer.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() => _currentlyPlayingUrl = null);
    });
  }

  Future<void> _markMessagesAsSeen() async {
    try {
      final messages = await _firestore
          .collection('chatrooms')
          .doc(widget.chatroomId)
          .collection('messages')
          .where('senderId', isEqualTo: widget.otherUserId)
          .where('seen', isEqualTo: false)
          .get();

      for (var doc in messages.docs) {
        await doc.reference.update({'seen': true});
      }

      await _firestore.collection('chatrooms').doc(widget.chatroomId).set({
        'unreadCount_$currentUid': 0,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint("Error marking messages seen: $e");
    }
  }

  void _toggleEmojiPicker() {
    FocusScope.of(context).unfocus();
    setState(() {
      _showEmoji = !_showEmoji;
    });
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final messageData = {
      'senderId': currentUid,
      'type': 'text',
      'text': text,
      'fileUrl': '',
      'fileName': '',
      'timestamp': FieldValue.serverTimestamp(),
      'seen': false,
      'replyText': replyingToMessage ?? '',
      'replySenderName': replyingToSenderName ?? '',
    };

    try {
      await _firestore
          .collection('chatrooms')
          .doc(widget.chatroomId)
          .collection('messages')
          .add(messageData);

      await _firestore.collection('chatrooms').doc(widget.chatroomId).set({
        'participants': [currentUid, widget.otherUserId],
        'lastMessage': text,
        'lastMessageTime': FieldValue.serverTimestamp(),
        'unreadCount_${widget.otherUserId}': FieldValue.increment(1),
        'unreadCount_$currentUid': 0,
      }, SetOptions(merge: true));

      _messageController.clear();

      setState(() {
        replyingToMessage = null;
        replyingToSenderName = null;
      });

      _scrollToBottom();
    } catch (e) {
      debugPrint("Send message error: $e");
    }
  }

  Future<void> _openCameraAndSendImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
      );

      if (image == null) return;

      setState(() {
        _isUploading = true;
      });

      final String fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${image.name}';
      final File file = File(image.path);

      final imageUrl = await uploadToCloudinary(file, resourceType: 'image');
      if (imageUrl == null) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Image upload failed')));
        }
        return;
      }

      await _firestore
          .collection('chatrooms')
          .doc(widget.chatroomId)
          .collection('messages')
          .add({
            'senderId': currentUid,
            'type': 'image',
            'text': '',
            'fileUrl': imageUrl,
            'fileName': fileName,
            'timestamp': FieldValue.serverTimestamp(),
            'seen': false,
            'replyText': replyingToMessage ?? '',
            'replySenderName': replyingToSenderName ?? '',
          });

      await _firestore.collection('chatrooms').doc(widget.chatroomId).set({
        'participants': [currentUid, widget.otherUserId],
        'lastMessage': '📷 Photo',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'unreadCount_${widget.otherUserId}': FieldValue.increment(1),
        'unreadCount_$currentUid': 0,
      }, SetOptions(merge: true));

      setState(() {
        replyingToMessage = null;
        replyingToSenderName = null;
      });

      _scrollToBottom();
    } catch (e) {
      debugPrint("Camera send error: $e");
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to send image: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _pickAndSendFile() async {
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
      );

      if (result == null || result.files.single.path == null) return;

      setState(() {
        _isUploading = true;
      });

      final PlatformFile pickedFile = result.files.single;
      final File file = File(pickedFile.path!);
      final String extension = pickedFile.extension?.toLowerCase() ?? '';

      final String type = _resolveFileType(extension);
      final String resourceType = _cloudinaryResourceTypeForMessageType(type);

      final fileUrl = await uploadToCloudinary(
        file,
        resourceType: resourceType,
      );

      if (fileUrl == null) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('File upload failed')));
        }
        return;
      }

      await _firestore
          .collection('chatrooms')
          .doc(widget.chatroomId)
          .collection('messages')
          .add({
            'senderId': currentUid,
            'type': type,
            'text': '',
            'fileUrl': fileUrl,
            'fileName': pickedFile.name,
            'timestamp': FieldValue.serverTimestamp(),
            'seen': false,
            'replyText': replyingToMessage ?? '',
            'replySenderName': replyingToSenderName ?? '',
          });

      await _firestore.collection('chatrooms').doc(widget.chatroomId).set({
        'participants': [currentUid, widget.otherUserId],
        'lastMessage': _lastMessagePreview(type, pickedFile.name),
        'lastMessageTime': FieldValue.serverTimestamp(),
        'unreadCount_${widget.otherUserId}': FieldValue.increment(1),
        'unreadCount_$currentUid': 0,
      }, SetOptions(merge: true));

      setState(() {
        replyingToMessage = null;
        replyingToSenderName = null;
      });

      _scrollToBottom();
    } catch (e) {
      debugPrint("File send error: $e");
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to send file: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  String _resolveFileType(String extension) {
    const imageExt = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};
    const videoExt = {'mp4', 'mov', 'avi', 'mkv', 'webm', '3gp'};
    const audioExt = {'mp3', 'wav', 'm4a', 'aac', 'ogg'};
    if (imageExt.contains(extension)) return 'image';
    if (videoExt.contains(extension)) return 'video';
    if (audioExt.contains(extension)) return 'audio';
    return 'file';
  }

  String _lastMessagePreview(String type, String fileName) {
    switch (type) {
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Video';
      case 'audio':
        return '🎵 Audio';
      default:
        return '📎 $fileName';
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openUserProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserProfilePage(userId: widget.otherUserId),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.only(top: 10, left: 8, right: 12, bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF111B21),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
            Expanded(
              child: InkWell(
                onTap: _openUserProfile,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: Colors.green.shade700,
                        backgroundImage:
                            (widget.otherUserImage != null &&
                                widget.otherUserImage!.isNotEmpty)
                            ? NetworkImage(widget.otherUserImage!)
                            : null,
                        child:
                            (widget.otherUserImage == null ||
                                widget.otherUserImage!.isEmpty)
                            ? Text(
                                widget.otherUserName.isNotEmpty
                                    ? widget.otherUserName[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StreamBuilder<DocumentSnapshot>(
                          stream: _firestore
                              .collection('users')
                              .doc(widget.otherUserId)
                              .snapshots(),
                          builder: (context, snapshot) {
                            final data =
                                snapshot.data?.data() as Map<String, dynamic>?;

                            final name = data?['name'] ?? widget.otherUserName;
                            final phone = data?['phone'] ?? '';

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 17,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  phone.toString().trim().isNotEmpty
                                      ? phone
                                      : 'Tap to view profile',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.7),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.videocam_outlined, color: Colors.white),
            ),
            IconButton(
              onPressed: () {},
              icon: const Icon(Icons.call_outlined, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyPreview() {
    if (replyingToMessage == null) return const SizedBox();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF202C33),
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: Colors.green.shade400, width: 4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  replyingToSenderName ?? '',
                  style: TextStyle(
                    color: Colors.green.shade300,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  replyingToMessage ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                replyingToMessage = null;
                replyingToSenderName = null;
              });
            },
            icon: const Icon(Icons.close, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      color: const Color(0xFF111B21),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildReplyPreview(),
          if (_isRecording)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                "🎤 Recording...",
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          if (_isPreviewMode)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF202C33),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _playLocalAudio,
                    icon: const Icon(Icons.play_arrow, color: Colors.white),
                  ),
                  const Expanded(
                    child: Text(
                      "Voice message ready",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    onPressed: _cancelRecording,
                    icon: const Icon(Icons.delete, color: Colors.red),
                  ),
                  IconButton(
                    onPressed: _sendRecordedAudio,
                    icon: const Icon(Icons.send, color: Colors.green),
                  ),
                ],
              ),
            ),
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 3),
            ),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF202C33),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _toggleEmojiPicker,
                        icon: const Icon(
                          Icons.emoji_emotions_outlined,
                          color: Colors.white70,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          focusNode: _messageFocusNode,
                          controller: _messageController,
                          style: const TextStyle(color: Colors.white),
                          minLines: 1,
                          maxLines: 5,
                          onTap: () {
                            if (_showEmoji) {
                              setState(() {
                                _showEmoji = false;
                              });
                            }
                          },
                          decoration: const InputDecoration(
                            hintText: "Type a message",
                            hintStyle: TextStyle(color: Colors.white54),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _pickAndSendFile,
                        icon: const Icon(
                          Icons.attach_file,
                          color: Colors.white70,
                        ),
                      ),
                      IconButton(
                        onPressed: _openCameraAndSendImage,
                        icon: const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 25,
                backgroundColor: _isRecording
                    ? Colors.red
                    : Colors.green.shade600,
                child: IconButton(
                  onPressed: () async {
                    final text = _messageController.text.trim();

                    if (_isPreviewMode) {
                      await _sendRecordedAudio();
                    } else if (text.isNotEmpty) {
                      await _sendMessage();
                    } else {
                      if (_isRecording) {
                        await _stopRecording();
                      } else {
                        await _startRecording();
                      }
                    }
                  },
                  icon: Icon(
                    _isPreviewMode
                        ? Icons.send
                        : _messageController.text.trim().isNotEmpty
                        ? Icons.send
                        : (_isRecording ? Icons.stop : Icons.mic),
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          if (_showEmoji)
            SizedBox(
              height: 300,
              child: EmojiPicker(
                textEditingController: _messageController,
                onEmojiSelected: (category, emoji) {},
                onBackspacePressed: () {},
                config: Config(
                  checkPlatformCompatibility: true,
                  emojiViewConfig: EmojiViewConfig(
                    emojiSizeMax:
                        28 *
                        (defaultTargetPlatform == TargetPlatform.iOS
                            ? 1.2
                            : 1.0),
                  ),
                  skinToneConfig: const SkinToneConfig(),
                  categoryViewConfig: const CategoryViewConfig(),
                  bottomActionBarConfig: const BottomActionBarConfig(),
                  searchViewConfig: const SearchViewConfig(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSeenTicks(bool isSeen) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.done_all,
          size: 18,
          color: isSeen ? Colors.blueAccent : Colors.white54,
        ),
      ],
    );
  }

  Widget _buildReplyBlock(String replySenderName, String replyText) {
    if (replyText.isEmpty) return const SizedBox();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: Colors.green.shade300, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            replySenderName,
            style: TextStyle(
              color: Colors.green.shade200,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            replyText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  IconData _getFileIcon(String fileName, String type) {
    final ext = fileName.split('.').last.toLowerCase();

    if (type == 'audio') return Icons.audiotrack;
    if (type == 'video') return Icons.videocam;
    if (ext == 'pdf') return Icons.picture_as_pdf;
    if (ext == 'doc' || ext == 'docx') return Icons.description;
    if (ext == 'xls' || ext == 'xlsx') return Icons.table_chart;
    if (ext == 'ppt' || ext == 'pptx') return Icons.slideshow;
    if (ext == 'zip' || ext == 'rar') return Icons.folder_zip;
    return Icons.insert_drive_file;
  }

  Widget _buildMessageContent(Map<String, dynamic> data) {
    final String type = data['type'] ?? 'text';
    final String text = data['text'] ?? '';
    final String fileUrl = data['fileUrl'] ?? '';
    final String fileName = data['fileName'] ?? 'File';

    if (type == 'image') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fileUrl.isNotEmpty)
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FullScreenImagePage(imageUrl: fileUrl),
                  ),
                );
              },
              child: Hero(
                tag: fileUrl,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    fileUrl,
                    width: 220,
                    height: 220,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 220,
                      height: 120,
                      alignment: Alignment.center,
                      color: Colors.black26,
                      child: const Text(
                        'Image not available',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ],
        ],
      );
    }

    if (type == 'audio') {
      final bool isPlaying = _currentlyPlayingUrl == fileUrl;

      return GestureDetector(
        onTap: () => _togglePlayAudio(fileUrl),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPlaying ? Icons.pause_circle : Icons.play_circle,
                color: Colors.white,
                size: 34,
              ),
              const SizedBox(width: 10),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Voice Message", style: TextStyle(color: Colors.white)),
                  SizedBox(height: 3),
                  Text(
                    "Tap to play",
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (type == 'video' || type == 'file') {
      return GestureDetector(
        onTap: () => _downloadAndOpenFile(fileUrl, fileName),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_getFileIcon(fileName, type), color: Colors.white),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      type.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 15),
    );
  }

  Widget _buildMessageBubble(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final bool isMe = data['senderId'] == currentUid;
    final bool isSeen = data['seen'] ?? false;
    final String type = data['type'] ?? 'text';
    final String text = data['text'] ?? '';
    final String replyText = data['replyText'] ?? '';
    final String replySenderName = data['replySenderName'] ?? '';

    Timestamp? ts = data['timestamp'];
    String time = '';
    if (ts != null) {
      final dt = ts.toDate();
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      time = '$hour:$minute $ampm';
    }

    String replyPreview = '';
    if (type == 'text') {
      replyPreview = text;
    } else if (type == 'image') {
      replyPreview = '📷 Photo';
    } else if (type == 'video') {
      replyPreview = '🎥 Video';
    } else if (type == 'audio') {
      replyPreview = '🎵 Audio';
    } else {
      replyPreview = '📎 ${data['fileName'] ?? 'File'}';
    }

    return GestureDetector(
      onLongPress: () {
        setState(() {
          replyingToMessage = replyPreview;
          replyingToSenderName = isMe ? 'You' : widget.otherUserName;
        });
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: isMe ? const Color(0xFF005C4B) : const Color(0xFF202C33),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildReplyBlock(replySenderName, replyText),
              _buildMessageContent(data),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Spacer(),
                  Text(
                    time,
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    _buildSeenTicks(isSeen),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessages() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('chatrooms')
          .doc(widget.chatroomId)
          .collection('messages')
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.green),
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Text(
              "No messages yet",
              style: TextStyle(color: Colors.white60),
            ),
          );
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _markMessagesAsSeen();
        });

        final docs = snapshot.data!.docs;

        return ListView.builder(
          controller: _scrollController,
          reverse: true,
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            return _buildMessageBubble(docs[index]);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B141A),
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(child: _buildMessages()),
          _buildMessageInput(),
        ],
      ),
    );
  }
}

class FullScreenImagePage extends StatelessWidget {
  final String imageUrl;

  const FullScreenImagePage({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: Hero(
          tag: imageUrl,
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) {
                return const Text(
                  "Image not loading",
                  style: TextStyle(color: Colors.white),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
