import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class CallScreen extends StatefulWidget {
  final String reporterName;
  final String? phoneNumber;

  const CallScreen({
    super.key,
    required this.reporterName,
    this.phoneNumber,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  bool _isMuted = false;
  bool _isSpeakerOn = false;

  String get _cleanPhone => (widget.phoneNumber ?? '').replaceAll(RegExp(r'[\s\-\.\(\)]'), '');

  String get _vnLocalPhone {
    if (_cleanPhone.startsWith('+84')) {
      return '0${_cleanPhone.substring(3)}';
    }
    if (_cleanPhone.startsWith('84') && _cleanPhone.length >= 11) {
      return '0${_cleanPhone.substring(2)}';
    }
    return _cleanPhone;
  }

  Future<void> _launchDirectCall() async {
    if (_cleanPhone.isEmpty) {
      _showNotice('Không tìm thấy số điện thoại của người báo cáo.');
      return;
    }
    final uri = Uri(scheme: 'tel', path: _cleanPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showNotice('Thiết bị không hỗ trợ gọi điện thoại trực tiếp.');
    }
  }

  Future<void> _launchZaloWifiCall() async {
    if (_vnLocalPhone.isEmpty) {
      _showNotice('Không tìm thấy số điện thoại để mở cuộc gọi Wi-Fi.');
      return;
    }
    final uri = Uri.parse('https://zalo.me/$_vnLocalPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showNotice('Không thể mở liên kết Zalo trên thiết bị này.');
    }
  }

  Future<void> _launchSms() async {
    if (_cleanPhone.isEmpty) {
      _showNotice('Không có số điện thoại để nhắn tin.');
      return;
    }
    final uri = Uri(scheme: 'sms', path: _cleanPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showNotice(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final hasPhone = _cleanPhone.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF14161D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Liên hệ cứu hộ', style: TextStyle(fontSize: 16)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const SizedBox(height: 28),
              Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withValues(alpha: 0.18),
                  border: Border.all(color: Colors.blue.shade300, width: 2),
                ),
                child: const Icon(Icons.person_rounded, color: Colors.blue, size: 54),
              ),
              const SizedBox(height: 20),
              Text(
                widget.reporterName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                hasPhone ? _vnLocalPhone : 'Chưa cập nhật số điện thoại',
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
              const SizedBox(height: 24),

              // Các phương thức gọi thực tế (VoWiFi / Di động / Zalo Wi-Fi)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: hasPhone ? _launchDirectCall : null,
                  icon: const Icon(Icons.call_rounded),
                  label: const Text(
                    'Gọi điện thoại / VoWiFi',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade600,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: hasPhone ? _launchZaloWifiCall : null,
                  icon: const Icon(Icons.wifi_calling_3_rounded, color: Colors.lightBlueAccent),
                  label: const Text(
                    'Gọi miễn phí qua Wi-Fi (Zalo)',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.lightBlueAccent),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const Spacer(),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildControlButton(
                    icon: _isMuted ? Icons.mic_off : Icons.mic,
                    label: _isMuted ? 'Đã tắt âm' : 'Mic bật',
                    active: _isMuted,
                    onTap: () => setState(() => _isMuted = !_isMuted),
                  ),
                  _buildControlButton(
                    icon: _isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                    label: _isSpeakerOn ? 'Loa ngoài' : 'Loa trong',
                    active: _isSpeakerOn,
                    onTap: () => setState(() => _isSpeakerOn = !_isSpeakerOn),
                  ),
                  _buildControlButton(
                    icon: Icons.sms_outlined,
                    label: 'Nhắn SMS',
                    active: false,
                    onTap: _launchSms,
                  ),
                ],
              ),
              const SizedBox(height: 32),

              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                  child: const Icon(Icons.call_end, color: Colors.white, size: 30),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: active ? Colors.blue.shade600 : Colors.white12,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
