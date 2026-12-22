import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class ApiConfig {
  // Đổi sang IPv4 LAN máy tính (xem bằng lệnh ipconfig) khi test trên điện thoại thật
  static const String _physicalDeviceUrl = 'http://192.168.1.100:8000';
  static const bool _usePhysicalDevice = false;

  static String get baseUrl {
    if (!kIsWeb && _usePhysicalDevice) {
      return _physicalDeviceUrl;
    }
    if (kIsWeb) {
      return 'http://127.0.0.1:8000';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }
}