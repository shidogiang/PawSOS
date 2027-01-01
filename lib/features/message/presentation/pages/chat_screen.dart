import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:paw_sos/core/location/location_service.dart';
import 'package:paw_sos/core/notifications/device_notification_service.dart';
import 'package:paw_sos/core/utils/external_launcher.dart';
import 'package:paw_sos/core/utils/image_compress_helper.dart';
import 'package:paw_sos/core/widgets/app_network_image.dart';
import 'package:paw_sos/features/message/data/models/message_model.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_bloc.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_event.dart';
import 'package:paw_sos/features/message/presentation/bloc/message_state.dart';

class ChatScreen extends StatefulWidget {
  final String reporterName;
  final String reportId;

  const ChatScreen({
    super.key,
    required this.reporterName,
    required this.reportId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final String? _myUserId = Supabase.instance.client.auth.currentUser?.id;
  bool _isSendingAttachment = false;

  @override
  void initState() {
    super.initState();
    DeviceNotificationService.instance.setActiveChat(widget.reportId);
    context.read<ChatBloc>().add(StartListeningChat(widget.reportId));
  }

  @override
  void dispose() {
    DeviceNotificationService.instance.clearActiveChat(widget.reportId);
    _msgCtrl.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;

    context.read<ChatBloc>().add(
          SendMessageEvent(reportId: widget.reportId, message: text),
        );
    _msgCtrl.clear();
  }

  Future<void> _reloadChat() async {
    context.read<ChatBloc>().add(StartListeningChat(widget.reportId));
    await Future.delayed(const Duration(milliseconds: 350));
  }

  void _showAttachmentMenu() {
    if (_isSendingAttachment) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0x1A2196F3),
                child: Icon(Icons.camera_alt_outlined, color: Colors.blue),
              ),
              title: const Text('Chụp ảnh hiện trường'),
              subtitle: const Text('Tự động nén & gửi nhanh tình trạng thú cưng'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0x1A9C27B0),
                child: Icon(Icons.photo_library_outlined, color: Colors.purple),
              ),
              title: const Text('Chọn ảnh từ thư viện'),
              subtitle: const Text('Gửi ảnh chỉ đường hoặc ảnh nhận diện bé'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0x1A4CAF50),
                child: Icon(Icons.my_location_rounded, color: Colors.green),
              ),
              title: const Text('Chia sẻ vị trí GPS hiện tại'),
              subtitle: const Text('Gửi tọa độ kèm nút mở chỉ đường Google Maps'),
              onTap: () {
                Navigator.pop(ctx);
                _sendCurrentLocation();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 90);
      if (picked == null || !mounted) return;

      setState(() => _isSendingAttachment = true);
      final original = File(picked.path);
      final compressed = await ImageCompressHelper.compressImage(original);
      if (!mounted) return;

      context.read<ChatBloc>().add(
            SendImageMessageEvent(
              reportId: widget.reportId,
              imageFile: compressed ?? original,
            ),
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể gửi ảnh: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingAttachment = false);
    }
  }

  Future<void> _sendCurrentLocation() async {
    setState(() => _isSendingAttachment = true);
    try {
      final res = await LocationService.instance.getCurrentLocation(
        highAccuracy: true,
        forceRefresh: true,
      );
      if (!mounted) return;

      if (!res.isSuccess || res.position == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? 'Không thể lấy vị trí GPS hiện tại.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final lat = res.position!.latitude.toStringAsFixed(6);
      final lng = res.position!.longitude.toStringAsFixed(6);
      context.read<ChatBloc>().add(
            SendMessageEvent(reportId: widget.reportId, message: '[LOC]$lat,$lng'),
          );
    } finally {
      if (mounted) setState(() => _isSendingAttachment = false);
    }
  }

  Future<void> _openMapsUrl(double lat, double lng) async {
    final ok = await ExternalLauncher.openGoogleMapsLocation(lat, lng);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể mở Google Maps trên thiết bị này.')),
      );
    }
  }

  void _previewImage(String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: AppNetworkImage(
                url: imageUrl,
                fit: BoxFit.contain,
                fallbackIcon: Icons.broken_image_outlined,
                fallbackIconSize: 48,
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.cardColor,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.blue.withValues(alpha: 0.15),
                  child: const Icon(Icons.person, color: Colors.blue),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                      border: Border.all(color: theme.cardColor, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.reporterName,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Text(
                    'Đang kết nối cứu hộ',
                    style: TextStyle(color: Colors.green, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_isSendingAttachment)
            const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reloadChat,
              child: BlocConsumer<ChatBloc, ChatState>(
                listenWhen: (prev, curr) =>
                    curr is ChatLoaded &&
                    curr.actionError != null &&
                    (prev is! ChatLoaded || prev.errorNonce != curr.errorNonce),
                listener: (context, state) {
                  if (state is ChatLoaded && state.actionError != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(state.actionError!),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                  }
                },
                builder: (context, state) {
                  if (state is ChatLoading) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(child: CircularProgressIndicator()),
                      ],
                    );
                  }
                  if (state is ChatLoaded) {
                    final messages = state.messages;

                    if (messages.isEmpty) {
                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 120),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline,
                                size: 64,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.4),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Hãy gửi tin nhắn, ảnh hoặc vị trí GPS để phối hợp cứu hộ!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ],
                      );
                    }

                    return ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMe = msg.senderId == _myUserId;
                        return _buildMessageBubble(msg, isMe);
                      },
                    );
                  }
                  return ListView(physics: const AlwaysScrollableScrollPhysics());
                },
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.cardColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  offset: const Offset(0, -4),
                  blurRadius: 10,
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: 'Gửi ảnh hoặc vị trí GPS',
                      icon: const Icon(Icons.add, color: Colors.blue),
                      onPressed: _isSendingAttachment ? null : _showAttachmentMenu,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: InputDecoration(
                        hintText: 'Nhập tin nhắn...',
                        hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.blue.shade600,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white, size: 20),
                      onPressed: _sendMessage,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessageModel msg, bool isMe) {
    final theme = Theme.of(context);
    final text = msg.message;
    final timeStr = _formatTime(msg.createdAt);

    Widget content;

    if (text.startsWith('[IMG]')) {
      final url = text.substring(5).trim();
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          GestureDetector(
            onTap: () => _previewImage(url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                url,
                width: 210,
                height: 160,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 210,
                  height: 110,
                  color: Colors.black12,
                  child: const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            timeStr,
            style: TextStyle(
              fontSize: 10,
              color: isMe ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    } else if (text.startsWith('[LOC]')) {
      final rawCoords = text.substring(5).trim().split(',');
      final lat = rawCoords.length == 2 ? double.tryParse(rawCoords[0]) : null;
      final lng = rawCoords.length == 2 ? double.tryParse(rawCoords[1]) : null;

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_on_rounded,
                size: 18,
                color: isMe ? Colors.white : Colors.red,
              ),
              const SizedBox(width: 6),
              Text(
                'Vị trí GPS đã chia sẻ',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isMe ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lat != null && lng != null
                ? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'
                : text.substring(5),
            style: TextStyle(
              fontSize: 12,
              color: isMe ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (lat != null && lng != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 32,
              child: ElevatedButton.icon(
                onPressed: () => _openMapsUrl(lat, lng),
                icon: const Icon(Icons.directions, size: 15),
                label: const Text('Mở Google Maps', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isMe ? Colors.white : Colors.blue.shade600,
                  foregroundColor: isMe ? Colors.blue.shade700 : Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              timeStr,
              style: TextStyle(
                fontSize: 10,
                color: isMe ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            text,
            style: TextStyle(
              color: isMe ? Colors.white : theme.colorScheme.onSurface,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            timeStr,
            style: TextStyle(
              fontSize: 10,
              color: isMe ? Colors.white70 : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
        decoration: BoxDecoration(
          color: isMe ? Colors.blue.shade600 : theme.cardColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe
              ? null
              : Border.all(color: theme.dividerColor.withValues(alpha: 0.4)),
        ),
        child: content,
      ),
    );
  }
}
